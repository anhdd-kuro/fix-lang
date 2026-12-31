/**
 * @file heatmapIntensity.test.ts
 */
import { describe, expect, it } from "vitest";
import { heatmapLevelClass, heatmapRatioClass } from "./heatmapIntensity";

describe("heatmapIntensity", () => {
  it("uses chart shades for non-zero levels", () => {
    expect(heatmapLevelClass(0)).toContain("bg-muted");
    expect(heatmapLevelClass(1)).toContain("bg-chart-2/20");
    expect(heatmapLevelClass(4)).toContain("bg-chart-2");
  });

  it("maps ratio buckets to chart shades", () => {
    expect(heatmapRatioClass(0, 10)).toContain("bg-muted");
    expect(heatmapRatioClass(2, 10)).toContain("bg-chart-2/20");
    expect(heatmapRatioClass(8, 10)).toContain("bg-chart-2");
  });
});
