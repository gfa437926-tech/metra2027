// No remote backend is configured by default.
// Supply local loopback URLs through the local development environment.
// The publishable/anon key is public by design; never place a service-role key here.
window.__METRA_CONFIG__ = Object.freeze({
  apiBaseUrl: '',
  supabaseUrl: '',
  supabaseAnonKey: ''
});
