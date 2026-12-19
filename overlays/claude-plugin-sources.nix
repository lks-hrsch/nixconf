# GitHub source pins shared by coding-agents/plugins/ (Claude Code and agy). Plain data,
# not a module (import-tree would eval it) — imported with `pkgs` by whichever module needs it.
pkgs: {
  # obra/superpowers — repo root is both the marketplace and the plugin
  superpowers = pkgs.fetchFromGitHub {
    owner = "obra";
    repo = "superpowers";
    rev = "522986dabe61efd8bee711a6ffe30df679cf6195"; # v7.1.0
    hash = "sha256-uAzQlxQtuWLyT1XQqm/NOSzkT5TXpQgWLH+tUWMiXSM=";
  };
  # DietrichGebert/ponytail — repo root is both the marketplace and the plugin
  ponytail = pkgs.fetchFromGitHub {
    owner = "DietrichGebert";
    repo = "ponytail";
    rev = "4b36f09c2754e7663f93afe1ee8b79b684e59356"; # v5.4.0
    hash = "sha256-kNRJM+H0I8UQxFu32lFKUZIgwU7jwZzi5vlVH7XzuAg=";
  };
}
