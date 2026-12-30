# Global instructions

## Web search
- Use the Kagi MCP tools for web searches instead of the built-in websearch tool (which has been failing).
- Tools are available in Code Mode; find exact signatures with `search("kagi")` if needed:
  - `kagi_search_fetch` — general search or news. Useful args: `workflow` ("search" | "news" | "videos" | "podcasts" | "images"), `time_relative` ("day" | "week" | "month"), `limit`, `extract_count` (fetches full page content inline as markdown), `include_domains` / `exclude_domains`, `lens_id` ("29" = News 360 multi-perspective coverage).
  - `kagi_extract` — extract a single page's full content as markdown by URL.
- For current-events questions, use `workflow: "news"` with `time_relative: "day"` and a small `extract_count` to pull full text from the best sources.

## Preferences
- (add persistent preferences here as they come up)
