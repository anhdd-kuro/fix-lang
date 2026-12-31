import { createServer } from "node:http";
import { afterEach, describe, expect, it } from "vitest";
import { keepAliveFetch } from "./httpKeepAlive";

const servers: ReturnType<typeof createServer>[] = [];

afterEach(async () => {
  await Promise.all(
    servers.splice(0).map(
      (server) =>
        new Promise<void>((resolve, reject) => {
          server.closeAllConnections();
          server.close((error) => (error ? reject(error) : resolve()));
        }),
    ),
  );
});

const listen = async (server: ReturnType<typeof createServer>) => {
  await new Promise<void>((resolve, reject) => {
    server.once("error", reject);
    server.listen(0, "127.0.0.1", resolve);
  });
  servers.push(server);

  const address = server.address();
  if (!address || typeof address === "string") {
    throw new Error("Expected an ephemeral TCP server address");
  }

  return `http://127.0.0.1:${String(address.port)}/`;
};

describe("keepAliveFetch", () => {
  it("uses a fetch implementation compatible with its undici dispatcher", async () => {
    const url = await listen(
      createServer((_request, response) => response.end("ok")),
    );
    const response = await keepAliveFetch(url);
    expect(response.status).toBe(200);
    await expect(response.text()).resolves.toBe("ok");
  });

  it("preserves the method, body and header overrides of a native Request", async () => {
    const url = await listen(
      createServer((request, response) => {
        response.setHeader("x-method", request.method ?? "");
        response.setHeader("x-test", request.headers["x-test"] ?? "");
        request.pipe(response);
      }),
    );
    const request = new Request(url, {
      method: "POST",
      headers: { "x-test": "original" },
      body: "message",
    });
    const response = await keepAliveFetch(request, {
      headers: { "x-test": "override" },
    });

    expect(response.url).toBe(url);
    expect(response.headers.get("x-method")).toBe("POST");
    expect(response.headers.get("x-test")).toBe("override");
    await expect(response.text()).resolves.toBe("message");
  });
});
