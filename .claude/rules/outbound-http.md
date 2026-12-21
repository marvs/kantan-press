---
paths:
  - "app/**/*.rb"
  - "spec/services/**/*.rb"
---

# Calling an outside service over HTTP

`Comments::TurnstileVerifier` and its spec are the worked example.

- **`require "net/http"` at the top of the file that uses it.** WebMock loads
  `net/http` in the suite, so a missing require passes every spec and raises
  `NameError` in the running app.
- **Set `open_timeout` and `read_timeout`.** A request thread waits as long as the
  call does.
- **A check that guards something fails closed.** A timeout, a network error, an
  error status or a reply that does not parse means "no", and the reason goes to
  the log. Rescue those errors by name, not `StandardError`.
- **Do not send `request.remote_ip` to a third party as the visitor's address.**
  Behind Cloudflare it is an edge server.
- **Cover each failure in the service spec with WebMock:** `to_timeout`,
  `to_raise(Errno::ECONNREFUSED)`, an error status, a body that is not JSON, and
  JSON that is not an object.
