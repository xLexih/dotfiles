# reach-mcp: multi-source social/web search MCP server (xyonium/reach-mcp).
# Built from the pinned flake input; credentials (X cookies, Zhihu, Searxng
# URL, ...) are never stored here, they come from the environment at runtime.
{
  python3Packages,
  reach-mcp-src,
}:
python3Packages.buildPythonApplication {
  pname = "reach-mcp";
  version = "0.9.2-unstable-2026-12-04";
  pyproject = true;

  src = reach-mcp-src;

  build-system = [python3Packages.setuptools];

  # Upstream needs mcp 1.x (FastMCP); nixpkgs ships 2.x, where FastMCP is
  # renamed MCPServer. mcp_1 is nixpkgs' own 1.x line (cached, tested).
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

  # The bird-search vendor dir ships JS data files setuptools would not
  # include without this (upstream relies on MANIFEST.in sdist packing).
  postInstall = ''
    rm -rf $out/${python3Packages.python.sitePackages}/reach_mcp/vendor
    mkdir -p $out/${python3Packages.python.sitePackages}/reach_mcp/vendor
    cp -r ${reach-mcp-src}/src/reach_mcp/vendor/bird-search \
      $out/${python3Packages.python.sitePackages}/reach_mcp/vendor/
  '';

  # No test suite runs offline (tests are marked `real`, live network).
  doCheck = false;

  meta = {
    description = "Multi-source search MCP server: Reddit, X, HN, GitHub, arXiv, weibo, zhihu and 25+ more";
    homepage = "https://github.com/xyonium/reach-mcp";
    license = python3Packages.lib.licenses.mit;
    mainProgram = "reach-mcp";
    platforms = python3Packages.lib.platforms.linux;
  };
}
