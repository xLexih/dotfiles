# reach-mcp: multi-source social/web search MCP server (xyonium/reach-mcp).
# Built from the pinned flake input; credentials (X cookies, Zhihu, Searxng
# URL, ...) are never stored here, they come from the environment at runtime.
{
  nodejs-slim,
  python3Packages,
  reach-mcp-src,
}:
python3Packages.buildPythonApplication {
  pname = "reach-mcp";
  version = "0.9.2-unstable-2026-12-04";
  pyproject = true;

  src = reach-mcp-src;

  build-system = [python3Packages.setuptools];

  # Reach imports FastMCP, renamed MCPServer in mcp 2.x.
  dependencies = with python3Packages; [
    mcp_1
    httpx
    httpx-sse
    pydantic
    pydantic-settings
    starlette
    uvicorn
    feedparser
    yt-dlp
  ];

  makeWrapperArgs = ["--prefix" "PATH" ":" "${nodejs-slim}/bin"];

  installCheckPhase = ''
    runHook preInstallCheck
    env -i HOME="$TMPDIR" "$out/bin/reach-mcp" --transport stdio </dev/null
    vendor="$out/${python3Packages.python.sitePackages}/reach_mcp/vendor/bird-search"
    diff -r src/reach_mcp/vendor/bird-search "$vendor"
    BIRD_DISABLE_BROWSER_COOKIES=1 AUTH_TOKEN=offline CT0=offline \
      ${nodejs-slim}/bin/node "$vendor/bird-search.mjs" --check
    runHook postInstallCheck
  '';

  meta = {
    description = "Multi-source search MCP server: Reddit, X, HN, GitHub, arXiv, weibo, zhihu and 25+ more";
    homepage = "https://github.com/xyonium/reach-mcp";
    license = python3Packages.lib.licenses.mit;
    mainProgram = "reach-mcp";
    platforms = python3Packages.lib.platforms.linux;
  };
}
