import { expect, it, vi } from "vitest";
import { fetchBedrockModels } from "./models";

vi.mock("@aws-sdk/client-bedrock", () => ({
  BedrockClient: class {
    async send() {
      return {
        modelSummaries: [
          {
            modelId: "new",
            outputModalities: ["TEXT"],
            modelLifecycle: { startOfLifeTime: new Date(1_700_000_000_999) },
          },
          { modelId: "undated", outputModalities: ["TEXT"] },
          { modelId: "image", outputModalities: ["IMAGE"] },
        ],
      };
    }
  },
  ListFoundationModelsCommand: vi.fn(),
}));

it("uses the Bedrock launch time in epoch seconds for text models", async () => {
  const models = await fetchBedrockModels({
    accessKeyId: "example",
    secretAccessKey: "example",
    region: "us-east-1",
  });
  expect(models).toMatchObject([
    { id: "new", created: 1_700_000_000 },
    { id: "undated", created: 0 },
  ]);
});
