/// Where the app finds its server.
///
/// Both values are public by design: they are inside every copy of the app.
/// The rules in supabase/migrations protect the data. The secret key and the
/// database password must never be put in this repository.
abstract final class SupabaseConfig {
  static const url = 'https://vgidhqgbqpwgbhyzcpnu.supabase.co';
  static const publishableKey =
      'sb_publishable_pCnyspaeuuvmzD3N_K9hFQ_8e4W7dTC';
}
