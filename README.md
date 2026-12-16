# marmot-http-server

The HTTP server entry point of MarmotLang: `export function handle(req: HttpRequest, …capabilities): HttpResponse`, served by `tiny_http` (synchronous, several request threads), with `http.match`, `http.json`, `http.text` and `http.empty`. Moved out of the core, which keeps the HTTP *client* (`net.get`).

```
marmot add <git url of this repository>@v0.1.0 --as http-server
marmot fetch
```
(`handle(req, db: Db)` with a database also needs the `sqlite` package.)

## What it gives

Reference: [docs/reference.md](docs/reference.md). The server rules:

- HTTP server: `export function handle(req: HttpRequest, db: Db): HttpResponse` (only the capabilities you need) — `HttpRequest = { method: string; path: string; query: Map<string, string>; headers: Map<string, string>; body: string }` (header names in lower case), `HttpResponse = { status: int; headers: Map<string, string>; body: string }` (the names of the web standard `Response`; sent as is). Build responses with `http.json(status, v: Json)`, `http.text(status, s)` and `http.empty(status)`; add headers with `{ ...res, headers: map.set(res.headers, "location", url) }`. A status outside 100 to 599 or a bad header name or value (line breaks and the like) is not sent; the response is 500.
- `http.match(req, "GET", "/todos/:id"): Option<{ id: string }>`: when the method and the segments that are not `:name` match, a record of the `:name` segments, percent-decoded; the pattern is a string literal and the fields come from it.
- `marmot run f.marmot.ts --port 8080 --db file` (`--port 0` picks a free port, `--host` defaults to 127.0.0.1) prints `listening on http://…` first. Several requests are handled at once (`--threads n`, default the number of CPUs clamped to 2 to 16; each thread has its own heap, the program stays sequential code). The `db` work of one request is one transaction: the first `db` call takes the database lock and the end of the request commits, so a `get` followed by an `update` is never overwritten by another request (requests that use the database run one after another; only requests that do not use it run together). If a request stops (overflow, division by zero and the like), only that request gets 500, its database changes are rolled back, the reason goes to stderr, and the server keeps serving. A crash inside `handle` prints the call chain on stderr and ends only that request.

## Layout

- `marmot.json`: `provides: ["http-server"]`, `native.modules: ["native/server.rs"]` (tiny_http, form_urlencoded, percent-encoding in `native/Cargo.toml`).
- `examples/todo-api`: the first real program (a todo REST API with a database).
- `tests/run.sh` (checker and run cases) and `tests/rust` (starts the compiled servers and talks HTTP: `MARMOT=<marmot> cargo test --manifest-path tests/rust/Cargo.toml`). Commit first: the tests add the packages as `<folder>@HEAD`.
