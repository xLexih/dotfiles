{
  inputs,
  pkgs,
}: let
  inherit (inputs.nixpkgs) lib;
in
  lib.packagesFromDirectoryRecursive {
    callPackage = lib.callPackageWith (pkgs // {reach-mcp-src = inputs.reach-mcp;});
    directory = ../pkgs;
  }
