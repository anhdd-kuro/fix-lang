import { createCn } from "cn/config";

import {
  CHAT_TEXT_TOKENS,
  RADIUS_TOKENS,
  SHADOW_TOKENS,
  SPACING_TOKENS,
  TEXT_TOKENS,
} from "../../styles/tokens";

const TYPE_GROUPS = [
  "font-size",
  "font-weight",
  "font-family",
  "leading",
  "tracking",
] as const;
const FLOW_GROUPS = [
  "display",
  "flex-direction",
  "gap",
  "gap-x",
  "gap-y",
] as const;

export const cn = createCn<"heading" | "stack" | "cluster" | "surface">({
  extend: {
    theme: {
      spacing: [...SPACING_TOKENS],
      text: [...TEXT_TOKENS, ...CHAT_TEXT_TOKENS],
      radius: [...RADIUS_TOKENS],
      shadow: [...SHADOW_TOKENS],
      container: ["page", "page-large", "chat"],
    },
    classGroups: {
      heading: [{ heading: ["1", "2", "3", "4"] }],
      stack: [{ stack: [...SPACING_TOKENS] }],
      cluster: [{ cluster: [...SPACING_TOKENS] }],
      surface: [{ surface: ["card", "popup", "dialog"] }],
    },
    conflictingClassGroups: {
      heading: [...TYPE_GROUPS],
      stack: ["cluster", ...FLOW_GROUPS],
      cluster: ["stack", ...FLOW_GROUPS],
      surface: ["bg-color", "text-color", "rounded", "shadow"],
    },
  },
});
