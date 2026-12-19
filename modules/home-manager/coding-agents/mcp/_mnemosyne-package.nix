{
  lib,
  buildPythonApplication,
  fetchPypi,
  setuptools,
  wheel,
  pyyaml,
  mcp,
  anyio,
  fastembed,
  onnxruntime,
  sqlite-vec,
  cryptography,
}:

buildPythonApplication rec {
  pname = "mnemosyne-memory";
  version = "4.0.0";
  pyproject = true;

  src = fetchPypi {
    pname = "mnemosyne_memory";
    inherit version;
    hash = "sha256-vuTbo8Lrc/N2TIljAV7vEGnworbx+q3xcC68Rm6PXQ0=";
  };

  build-system = [
    setuptools
    wheel
  ];

  # core + mcp + embeddings + sync (cryptography, for the planned encrypted multi-machine sync);
  # llm extra skipped (heavy llama-cpp/ctransformers builds): consolidation uses the remote LLMs in mnemosyne.nix.
  dependencies = [
    cryptography
    pyyaml
    mcp
    anyio
    fastembed
    onnxruntime
    sqlite-vec
  ];

  pythonImportsCheck = [ "mnemosyne" ];
  doCheck = false;

  meta = {
    description = "Local SQLite-backed AI memory layer with an MCP server";
    homepage = "https://github.com/mnemosyne-oss/mnemosyne";
    license = lib.licenses.mit;
    mainProgram = "mnemosyne";
  };
}
