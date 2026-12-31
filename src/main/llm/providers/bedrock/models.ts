/**
 * @file bedrock/models.ts
 * @description Live AWS Bedrock foundation-model list.
 */
import {
  BedrockClient,
  ListFoundationModelsCommand,
} from "@aws-sdk/client-bedrock";
import type { Model } from "~/features/providers/shared/providers";

export type BedrockCredentials = {
  accessKeyId: string;
  secretAccessKey: string;
  region: string;
};

export const fetchBedrockModels = async (
  credentials: BedrockCredentials,
): Promise<Model[]> => {
  const client = new BedrockClient({
    region: credentials.region,
    credentials: {
      accessKeyId: credentials.accessKeyId,
      secretAccessKey: credentials.secretAccessKey,
    },
  });
  const response = await client.send(new ListFoundationModelsCommand({}));
  const models = response.modelSummaries ?? [];
  return models.flatMap((entry) => {
    const modelId = entry.modelId;
    if (!modelId || !(entry.outputModalities ?? []).includes("TEXT")) {
      return [];
    }
    const launchedAt = entry.modelLifecycle?.startOfLifeTime?.getTime() ?? 0;
    return [
      {
        id: modelId,
        name: entry.modelName ?? modelId,
        created: Number.isFinite(launchedAt)
          ? Math.floor(launchedAt / 1000)
          : 0,
        provider: "bedrock" as const,
      },
    ];
  });
};
