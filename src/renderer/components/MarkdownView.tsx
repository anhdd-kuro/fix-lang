/**
 * @file MarkdownView.tsx
 * @description Renders a GFM markdown string (tables, fenced code, strikethrough,
 * task lists, …) with `react-markdown` + `remark-gfm`. Self-contained on
 * purpose — the Ask AI result window is the first consumer, and this file
 * does not share a `Components` map with `SettingUpdates.tsx`'s release-notes
 * renderer, which lives outside this feature's scope.
 *
 * Every element override uses existing theme tokens only (`bg-card`,
 * `border-border`, `text-muted-foreground`, …) so all generated themes stay
 * correct — never a hardcoded hex/rgb colour.
 *
 * react-markdown v10 hardcodes `passNode: true`, so every override receives
 * a `node` prop (the hast element) alongside the real DOM attributes. Every
 * override below destructures `node` out (as the unused `_node`) before
 * spreading the rest onto the DOM element — otherwise `node="[object
 * Object]"` leaks onto the real tag.
 *
 * The markdown here is MODEL-CONTROLLED (an Ask AI answer, steerable by a
 * prompt injection sitting in the text the user selected), which is what the
 * `img` and `a` overrides are about:
 *
 * - `img` renders NOTHING. An `<img>` fetches its URL the instant it mounts,
 *   with no click and no confirmation, so an injected answer could turn the
 *   result window into a read receipt — or exfiltrate the selection by
 *   encoding it into the URL, reaching a host the user never connected a
 *   provider to. `SettingUpdates.tsx` suppresses `img` in release notes for
 *   the same reason.
 * - `a` routes through the `openExternalLink` bridge instead of carrying
 *   `target="_blank"`. Neither Ask window installs a `setWindowOpenHandler`,
 *   so `_blank` would get Electron's default window-open behaviour: an
 *   unmanaged app-owned BrowserWindow, outside the result-window cap and
 *   lifecycle, rendering a remote page with a preload attached. The bridge
 *   opens the system browser and validates http/https in main.
 */
import ReactMarkdown, { type Components } from "react-markdown";
import remarkGfm from "remark-gfm";

const components: Components = {
  a: ({ node: _node, children, href, ...props }) => (
    <a
      {...props}
      href={href}
      onClick={(event) => {
        event.preventDefault();
        if (href) {
          void window.electronAPI.openExternalLink(href);
        }
      }}
      className="text-primary underline underline-offset-2 hover:text-primary-hover"
    >
      {children}
    </a>
  ),
  blockquote: ({ node: _node, children, ...props }) => (
    <blockquote
      {...props}
      className="flex flex-col gap-xs border-s-2 border-border ps-sm text-muted-foreground"
    >
      {children}
    </blockquote>
  ),
  code: ({ node: _node, className, ...props }) => (
    <code
      {...props}
      className={`rounded-xs bg-muted p-xxs font-mono text-mono ${className ?? ""}`}
    />
  ),
  h1: ({ node: _node, ...props }) => <h1 className="heading-2" {...props} />,
  h2: ({ node: _node, ...props }) => <h2 className="heading-3" {...props} />,
  h3: ({ node: _node, ...props }) => <h3 className="heading-3" {...props} />,
  h4: ({ node: _node, ...props }) => <h4 className="heading-4" {...props} />,
  h5: ({ node: _node, ...props }) => <h5 className="heading-4" {...props} />,
  h6: ({ node: _node, ...props }) => <h6 className="heading-4" {...props} />,
  hr: ({ node: _node, ...props }) => (
    <hr {...props} className="border-border" />
  ),
  // Renders nothing at all — see the file header. Not styled-and-kept: an
  // `<img>` that reaches the DOM has already made the request.
  img: () => null,
  li: ({ node: _node, ...props }) => (
    <li className="[&>p+*]:pt-xs" {...props} />
  ),
  ol: ({ node: _node, children, ...props }) => (
    <ol {...props} className="list-decimal space-y-xxs ps-lg">
      {children}
    </ol>
  ),
  pre: ({ node: _node, children, ...props }) => (
    <pre
      {...props}
      className="overflow-x-auto rounded-md bg-muted p-sm [&_code]:bg-transparent [&_code]:p-0"
    >
      {children}
    </pre>
  ),
  strong: ({ node: _node, children, ...props }) => (
    <strong {...props} className="font-medium text-foreground">
      {children}
    </strong>
  ),
  table: ({ node: _node, children, ...props }) => (
    <div className="overflow-x-auto">
      <table {...props} className="w-full border-collapse text-body-sm">
        {children}
      </table>
    </div>
  ),
  td: ({ node: _node, children, ...props }) => (
    <td {...props} className="border border-border px-xs py-xxs align-top">
      {children}
    </td>
  ),
  th: ({ node: _node, children, ...props }) => (
    <th
      {...props}
      className="border border-border bg-muted px-xs py-xxs text-left font-medium"
    >
      {children}
    </th>
  ),
  ul: ({ node: _node, children, ...props }) => (
    <ul {...props} className="list-disc space-y-xxs ps-lg">
      {children}
    </ul>
  ),
};

export const MarkdownView = ({ markdown }: { markdown: string }) => (
  <div className="flex min-w-0 flex-col gap-sm text-body wrap-anywhere [&_table]:wrap-break-word [&_td_a]:wrap-anywhere">
    <ReactMarkdown remarkPlugins={[remarkGfm]} components={components}>
      {markdown}
    </ReactMarkdown>
  </div>
);

export default MarkdownView;
