# ryzen_smu kernel module from brauliobo/ryzen_smu (the fork zensmu pins in its
# packaging/ryzen_smu.lock): zensmu's atomic /dev/ryzen_smu ioctl transport needs >= 0.3.0,
# nixpkgs ships the amkillam fork at 0.1.7.
# Soft boundary: only applies while nixpkgs' ryzen-smu is older, so an upstream bump wins.
# TODO: drop once nixpkgs' ryzen-smu reaches 0.3.0.
_final: prev:
let
  version = "0.3.0";
  withRyzenSmu =
    kp:
    if builtins.isAttrs kp && kp ? extend then
      kp.extend (
        _: kprev: {
          ryzen-smu =
            if prev.lib.versionOlder kprev.ryzen-smu.version version then
              kprev.ryzen-smu.overrideAttrs {
                inherit version;
                src = prev.fetchFromGitHub {
                  owner = "brauliobo";
                  repo = "ryzen_smu";
                  tag = "v${version}";
                  hash = "sha256-Jl3tVE/pddtoRytjPgIcngD+qxj9nVFktrraCe3Ot+4=";
                };
              }
            else
              kprev.ryzen-smu;
        }
      )
    else
      kp;
in
{
  # linuxPackages_<ver> aliases resolve through final.linuxKernel.packages, so mapping it covers them.
  linuxKernel = prev.linuxKernel // {
    packages = builtins.mapAttrs (_: withRyzenSmu) prev.linuxKernel.packages;
    packageAliases = builtins.mapAttrs (_: withRyzenSmu) prev.linuxKernel.packageAliases;
  };
}
