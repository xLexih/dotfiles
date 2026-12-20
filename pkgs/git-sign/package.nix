# Use the same SSH and OpenPGP tools that Git will find at commit time.
{
  coreutils,
  diffutils,
  gawk,
  git,
  gnugrep,
  writeShellApplication,
}:
writeShellApplication {
  name = "git-sign";
  runtimeInputs = [coreutils diffutils gawk git gnugrep];
  text = builtins.readFile ./git-sign.sh;
}
