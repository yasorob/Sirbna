"""Adds what the notifications library needs to the Gradle file that
`flutter create` makes. Run once, after it."""

import pathlib
import re

path = pathlib.Path("android/app/build.gradle.kts")
text = path.read_text()
if "isCoreLibraryDesugaringEnabled" not in text:
    text, found = re.subn(
        r"compileOptions \{\n",
        "compileOptions {\n        isCoreLibraryDesugaringEnabled = true\n",
        text,
        count=1,
    )
    if not found:
        raise SystemExit("The Gradle template changed: no compileOptions block.")
    text, found = re.subn(
        r"compileSdk = flutter\.compileSdkVersion", "compileSdk = 37", text
    )
    if not found:
        raise SystemExit("The Gradle template changed: no compileSdk line.")
    text += (
        "\ndependencies {\n"
        '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")\n'
        '    testImplementation("junit:junit:4.13.2")\n'
        '    testImplementation("androidx.test:core:1.6.1")\n'
        '    testImplementation("org.robolectric:robolectric:4.16")\n'
        "}\n"
        # The pictures of the widgets need the app's own font and colors.
        "\nandroid.testOptions.unitTests.isIncludeAndroidResources = true\n"
        "tasks.withType<Test> {\n"
        "    testLogging.exceptionFormat = "
        "org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL\n}\n"
    )
    path.write_text(text)
print(text)
