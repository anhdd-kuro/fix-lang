/**
 * @file bedrock/request.ts
 * @description AWS Bedrock inference through the AI SDK.
 */
import { createAmazonBedrock } from "@ai-sdk/amazon-bedrock";
import { generateText } from "ai";
import { resolveBedrockRegion } from "~/features/providers/shared/bedrockEndpoint";
import {
  getCurrentProfileId,
  getProviderEndpoint,
} from "~/features/providers/store/apiStore";
import { getProfileSecret } from "~/features/providers/store/profileSecretStore";
import {
  sumTokenField,
  toConversation,
  usageCounts,
  type AIRequestOptions,
  type AIRequestResponse,
} from "~/main/ai.request/requestTypes";
import {
  aiSdkCallSettings,
  aiSdkSystemOption,
} from "~/main/llm/providers/aiSdkCallSettings";
import { msg } from "~/features/i18n/shared/message";
import { notifyRequestError } from "~/main/notifications/error";

export const makeBedrockAIRequest = async (options: AIRequestOptions) => {
  const profileId = getCurrentProfileId();
  if (!profileId) {
    const error = new Error("No active profile.");
    notifyRequestError(
      options,
      error,
      msg("notifications.error.noActiveProfile.body"),
    );
    throw error;
  }

  const accessKeyId = await getProfileSecret(profileId, "bedrock", "api");
  const secretAccessKey = await getProfileSecret(
    profileId,
    "bedrock",
    "secret",
  );
  if (!accessKeyId || !secretAccessKey) {
    const error = new Error("AWS Bedrock credentials are missing.");
    notifyRequestError(
      options,
      error,
      msg("notifications.error.providerCredentials.body", {
        provider: "AWS Bedrock",
      }),
    );
    throw error;
  }

  const rawMessages = options.messages;
  if (!rawMessages || rawMessages.length === 0) {
    throw new Error("makeBedrockAIRequest requires non-empty messages.");
  }

  try {
    // SAFETY: production calls arrive only through the provider registry from
    // `makeAIRequest`, which always sets `model` to the resolved raw model id.
    const modelId = options.model as string;
    const region = resolveBedrockRegion(getProviderEndpoint("bedrock"));
    const bedrock = createAmazonBedrock({
      region,
      accessKeyId: accessKeyId.trim(),
      secretAccessKey: secretAccessKey.trim(),
    });
    const conversation = toConversation(rawMessages);
    const request = () =>
      generateText({
        model: bedrock(modelId),
        ...aiSdkSystemOption(conversation.system),
        messages: conversation.messages,
        topP: options.top_p,
        ...aiSdkCallSettings(options),
      });
    const responses = await Promise.all(
      Array.from({ length: Math.max(1, options.n ?? 1) }, request),
    );
    const counts = responses.map((response) => usageCounts(response.usage));

    const reasoningTexts = responses
      .map((response) => response.reasoningText)
      .filter((text): text is string => text != null && text.length > 0);
    const result: AIRequestResponse = {
      content: responses.map((response) => response.text),
      prompts: responses.map((response) => response.text),
      promptTokens: sumTokenField(counts, "promptTokens"),
      completionTokens: sumTokenField(counts, "completionTokens"),
      model: modelId,
      provider: "bedrock",
      // Converse returns no response body (so no `include`); the SDK reports the model on `response.modelId`.
      resolvedModel: responses[0]?.response.modelId ?? modelId,
    };
    if (reasoningTexts.length > 0) result.reasoningTexts = reasoningTexts;
    return result;
  } catch (error) {
    console.error("makeBedrockAIRequest error:", error);
    notifyRequestError(
      options,
      error,
      msg("notifications.error.providerRequest.body", {
        provider: "AWS Bedrock",
      }),
    );
    throw error;
  }
};
