# HTTP

> Moved from the core reference (`marmot doc` pages) when the HTTP server became the `http-server` package; the examples were checked by the compiler then.

The HTTP server entry point `handle` and `http.*`. `marmot run f.marmot.ts --port 8080 --db file`.

## http.match

```ts
http.match(req: HttpRequest, method: string, pattern: string): Option<{ name: string, … }>
```

When the method is the same and every segment that is not `:name` is the same, a record with the `:name` segments as fields (percent-decoded). The pattern is a string literal and the result type comes from it: `"/todos/:id"` → `Option<{ id: string }>`, so `m.value.id`. The server entry point is `export function handle(req: HttpRequest, …capabilities): HttpResponse`.

- Differs from TS: One function instead of an Express-style router.
- Example: `http.match({ method: "GET", path: "/todos/7", query: map.empty<string, string>(), headers: map.empty<string, string>(), body: "" }, "GET", "/todos/:id")`

## http.json

```ts
http.json(status: int, value: Json): HttpResponse
```

A response with a `Json` value as the body (`content-type: application/json`). To add headers: `{ ...res, headers: map.set(res.headers, "location", url) }`.

- Differs from TS: Instead of the web standard `Response.json(value, { status })`.
- Example: `http.json(201, json.encode({ id: "n1" }))`

## http.text

```ts
http.text(status: int, text: string): HttpResponse
```

A response with a text body (`content-type: text/plain; charset=utf-8`).

- Differs from TS: Instead of `new Response(text, { status })`.
- Example: `http.text(200, "pong")`

## http.empty

```ts
http.empty(status: int): HttpResponse
```

A response without body or headers (`204 No Content` and the like).

- Differs from TS: Instead of `new Response(null, { status })`.
- Example: `http.empty(204)`

## HttpRequest

```ts
type HttpRequest = { body: string; headers: Map<string, string>; method: string; path: string; query: Map<string, string> }
```

An HTTP request (the argument of `handle`). Header names in `headers` are lower case; repeated names are joined with `, `.

## HttpResponse

```ts
type HttpResponse = { body: string; headers: Map<string, string>; status: int }
```

An HTTP response (the result of `handle`): like the web standard `Response`, `status`, `headers` and a text `body`. Made with `http.json`, `http.text` and `http.empty`.

