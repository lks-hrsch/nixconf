# Mnemosyne's Python environment, settings and tested hook. deimos imports it too, so it may depend on `pkgs` only.
{ pkgs }:
let
  # The workstation's cudaSupport would compile onnxruntime and OpenCV for a tiny embedding model.
  cpuPkgs = import pkgs.unstable.path {
    inherit (pkgs.stdenv.hostPlatform) system;
    config = pkgs.unstable.config // {
      cudaSupport = false;
    };
  };
  python = cpuPkgs.python3.withPackages (ps: [
    (ps.toPythonModule (ps.callPackage ./_mnemosyne-package.nix { }))
  ]);

  settings = {
    MNEMOSYNE_DEFAULT_SCOPE = "global";
    # the default drops strong embedding matches that share few words with the query
    MNEMOSYNE_LEXICAL_GATE_MIN = "0";
    # the default (2048) needs ~3000 instead of ~110 LLM calls per 5000 notes
    MNEMOSYNE_LLM_N_CTX = "32000";
    # the default (3) ranks summaries so low that search misses about half of them; 1 crowds out the notes themselves
    MNEMOSYNE_CONSOLIDATION_TIER = "2";
    # it saves notes during sleep, and every save deletes the session's unconsolidated notes older than 7 days
    MNEMOSYNE_SLEEP_MODEL_REFRESH_ENABLED = "false";
    # not writable: without an LLM answer it would download a 656 MB model that nothing here can run
    MNEMOSYNE_MODEL_CACHE_DIR = "/var/empty";
  };
in
{
  inherit python settings;

  # Tested without a network, so without the embedding model.
  scripts =
    pkgs.runCommand "mnemosyne-scripts"
      {
        env = settings;
      }
      ''
        mkdir $out
        cp ${../hooks/mnemosyne.py} $out/mnemosyne_hook.py
        ${python}/bin/python ${../hooks/mnemosyne.test.py} $out/mnemosyne_hook.py
      '';
}
