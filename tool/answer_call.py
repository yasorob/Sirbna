"""The other side of a voice call, for tool/device_test.py. Reads the offer,
writes the answer, and then says how much sound has come in when asked."""

import asyncio
import json
import sys

from aiortc import RTCPeerConnection, RTCSessionDescription
from aiortc.mediastreams import AudioStreamTrack

got = {"frames": 0, "loudest": 0, "state": "new"}


async def listen(track):
    while True:
        frame = await track.recv()
        got["frames"] += 1
        got["loudest"] = max(got["loudest"], int(abs(frame.to_ndarray().astype(int)).max()))


async def main():
    line = asyncio.get_running_loop().run_in_executor
    offer = json.loads(json.loads(await line(None, sys.stdin.readline)))
    peer = RTCPeerConnection()
    peer.addTrack(AudioStreamTrack())

    @peer.on("track")
    def on_track(track):
        asyncio.ensure_future(listen(track))

    @peer.on("connectionstatechange")
    def on_state():
        got["state"] = peer.connectionState

    await peer.setRemoteDescription(RTCSessionDescription(offer["sdp"], offer["type"]))
    await peer.setLocalDescription(await peer.createAnswer())
    local = peer.localDescription
    print(json.dumps(json.dumps({"type": local.type, "sdp": local.sdp})), flush=True)
    while await line(None, sys.stdin.readline):
        print(json.dumps(got), flush=True)
    await peer.close()


asyncio.run(main())
