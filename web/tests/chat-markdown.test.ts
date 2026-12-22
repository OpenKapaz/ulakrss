import { describe, expect, test } from "bun:test";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";

import { ChatMarkdown, sanitizeMarkdownHref } from "../src/components/ai-elements/chat-markdown";

describe("sanitizeMarkdownHref", () => {
  test("allows http, https, and mailto URLs and trims whitespace", () => {
    expect(sanitizeMarkdownHref("  https://example.com/news  ")).toBe("https://example.com/news");
    expect(sanitizeMarkdownHref("http://example.org")).toBe("http://example.org");
    expect(sanitizeMarkdownHref("mailto:test@example.com")).toBe("mailto:test@example.com");
  });

  test("blocks unsafe or invalid URLs", () => {
    expect(sanitizeMarkdownHref("javascript:alert(1)")).toBeNull();
    expect(sanitizeMarkdownHref("JAVASCRIPT:alert(1)")).toBeNull();
    expect(sanitizeMarkdownHref("data:text/html,<script>alert(1)</script>")).toBeNull();
    expect(sanitizeMarkdownHref("file:///etc/passwd")).toBeNull();
    expect(sanitizeMarkdownHref("vbscript:msgbox(1)")).toBeNull();
    expect(sanitizeMarkdownHref("/relative/path")).toBeNull();
    expect(sanitizeMarkdownHref("")).toBeNull();
    expect(sanitizeMarkdownHref("   ")).toBeNull();
    expect(sanitizeMarkdownHref(undefined)).toBeNull();
  });
});

describe("ChatMarkdown", () => {
  test("renders headings, lists, GFM tables, and code inside typeset-chat container", () => {
    const md = [
      "## Weekly Summary",
      "",
      "- First item with `inline code`",
      "- Second item",
      "",
      "| Topic | Count |",
      "| --- | --- |",
      "| Security | 3 |",
      "",
      "```ts",
      "console.log('hi');",
      "```",
    ].join("\n");

    const html = renderToStaticMarkup(createElement(ChatMarkdown, { content: md }));

    expect(html).toContain('class="typeset typeset-chat max-w-none"');
    expect(html).toContain("<h2>Weekly Summary</h2>");
    expect(html).toContain("<ul>");
    expect(html).toContain("<li>First item with <code>inline code</code></li>");
    expect(html).toContain("<table>");
    expect(html).toContain("<thead>");
    expect(html).toContain("<pre><code");
  });

  test("opens safe links in new tab and strips unsafe links and raw HTML", () => {
    const md = [
      "Safe: [Example](https://example.com/post)",
      "Unsafe: [Click](javascript:alert(1))",
      "Raw: <script>alert(1)</script>",
    ].join("\n\n");

    const html = renderToStaticMarkup(createElement(ChatMarkdown, { content: md }));

    expect(html).toContain(
      '<a href="https://example.com/post" target="_blank" rel="noopener noreferrer">Example</a>',
    );
    expect(html).not.toContain('href="javascript:');
    expect(html).toContain("<span>Click</span>");
    expect(html).not.toContain("<script>");
    expect(html).toContain("&lt;script&gt;alert(1)&lt;/script&gt;");
  });
});
