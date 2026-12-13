# `git sign`: set up commit signing (SSH or OpenPGP) for one repository.
# ssh, ssh-keygen and gpg come from the system PATH on purpose: git uses
# those at commit time, so the built-in test checks the real setup.
{
  coreutils,
  gawk,
  git,
  gnugrep,
  writeShellApplication,
  # Tolerated extra scope from the pkgs/ callPackage wrappers (source inputs
  # other packages build from, e.g. reach-mcp-src).
  ...
}:
writeShellApplication {
  name = "git-sign";
  runtimeInputs = [coreutils gawk git gnugrep];
  text = builtins.readFile ./git-sign.sh;
}
