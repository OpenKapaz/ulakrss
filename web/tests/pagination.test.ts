import { describe, expect, test } from "bun:test";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";

import {
  getVisiblePages,
  PaginationControls,
  parseJumpPage,
} from "../src/components/PaginationControls";

describe("getVisiblePages", () => {
  test("returns [1] for single-page results", () => {
    expect(getVisiblePages(1, 1)).toEqual([1]);
    expect(getVisiblePages(5, 0)).toEqual([1]);
  });

  test("always includes first and last page with ellipses for gaps", () => {
    expect(getVisiblePages(1, 2)).toEqual([1, 2]);
    expect(getVisiblePages(1, 5)).toEqual([1, 2, "ellipsis", 5]);
    expect(getVisiblePages(3, 5)).toEqual([1, 2, 3, 4, 5]);
    expect(getVisiblePages(5, 10)).toEqual([1, "ellipsis", 4, 5, 6, "ellipsis", 10]);
    expect(getVisiblePages(10, 10)).toEqual([1, "ellipsis", 9, 10]);
    expect(getVisiblePages(5, 67, 0)).toEqual([1, "ellipsis", 5, "ellipsis", 67]);
    expect(getVisiblePages(1, 67, 0)).toEqual([1, "ellipsis", 67]);
    expect(getVisiblePages(67, 67, 0)).toEqual([1, "ellipsis", 67]);
  });
});

describe("parseJumpPage", () => {
  test("parses valid positive integers and clamps above totalPages", () => {
    expect(parseJumpPage("1", 67)).toBe(1);
    expect(parseJumpPage(" 12 ", 67)).toBe(12);
    expect(parseJumpPage("999", 67)).toBe(67);
  });

  test("rejects empty, zero, negative, and non-numeric inputs", () => {
    expect(parseJumpPage("", 67)).toBeNull();
    expect(parseJumpPage("   ", 67)).toBeNull();
    expect(parseJumpPage("0", 67)).toBeNull();
    expect(parseJumpPage("-3", 67)).toBeNull();
    expect(parseJumpPage("3.5", 67)).toBeNull();
    expect(parseJumpPage("abc", 67)).toBeNull();
  });
});

describe("PaginationControls", () => {
  test("renders First, Previous, Next, Last, first/last page numbers, and jump input", () => {
    const html = renderToStaticMarkup(
      createElement(PaginationControls, {
        currentPage: 5,
        totalPages: 67,
        totalItems: 1662,
        pageSize: 25,
        onPageChange: () => {},
        compact: true,
      }),
    );

    expect(html).toContain("First");
    expect(html).toContain("Previous");
    expect(html).toContain("Next");
    expect(html).toContain("Last");
    expect(html).toContain(">1<");
    expect(html).toContain(">5<");
    expect(html).toContain(">67<");
    expect(html).toContain('aria-label="Jump to page"');
    expect(html).toContain("Page 5 of 67 (1662)");
  });
});
