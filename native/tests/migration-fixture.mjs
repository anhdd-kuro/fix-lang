// Independent writer for synthetic 0.38 files. Never use the user's Keychain.
import { createCipheriv, pbkdf2Sync, randomBytes } from "node:crypto";
import { writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";

const root = process.argv[2];
function write(name, value) {
  writeFileSync(join(root, name), value);
}
const config = JSON.stringify({
  currentProfileId: "work",
  profiles: [
    { id: "home", name: "Home", settings: { apiKey: "fixture-home" } },
    {
      id: "work",
      name: "Work",
      settings: {
        selectedModel: "openai::fixture",
        models: [{ id: "fixture", provider: "openai" }],
        settingsCorrect: {
          presets: [
            { id: "correction", name: "Fix", hotkey: "Command+Shift+L" },
          ],
        },
      },
    },
  ],
});
const iv = randomBytes(16);
for (const legacy of [true, false]) {
  const salt = legacy ? [...iv].join(",") : iv;
  const key = pbkdf2Sync(
    "fixlang-secure-encryption-key",
    salt,
    10000,
    32,
    "sha512",
  );
  const cipher = createCipheriv("aes-256-cbc", key, iv);
  write(
    legacy ? "previous.json" : "config.json",
    Buffer.concat([
      iv,
      Buffer.from(":"),
      cipher.update(config),
      cipher.final(),
    ]),
  );
}
const key = pbkdf2Sync("fixture-password", "saltysalt", 1003, 16, "sha1");
for (const [file, value] of [
  ["openai-api-key.work.enc", "fixture-openai"],
  ["openrouter-provisioning.enc", "fixture-admin"],
  ["bedrock-secret-key.home.enc", "fixture-bedrock"],
  ["openai-api-key.enc", "fixture-router"],
]) {
  const cipher = createCipheriv("aes-128-cbc", key, Buffer.alloc(16, 32));
  write(
    file,
    Buffer.concat([
      Buffer.from("v10"),
      cipher.update(value),
      cipher.final(),
    ]).toString("base64"),
  );
}
mkdirSync(join(root, "logs/2026-11-01"), { recursive: true });
write("logs/2026-11-01/fixlang.jsonl", '{"event":"fixture"}\n');
write("locale.json", '{"locale":"ja"}');
