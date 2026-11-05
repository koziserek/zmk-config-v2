{ pkgs ? import <nixpkgs> {} }:
pkgs.mkShell {
  packages = with pkgs; [ cmake ninja dtc gcc-arm-embedded git gperf
    (python3.withPackages (p: with p; [ west pyelftools pyyaml pykwalify packaging jsonschema intelhex anytree setuptools ])) ];
  ZEPHYR_TOOLCHAIN_VARIANT = "gnuarmemb";
  GNUARMEMB_TOOLCHAIN_PATH = "${pkgs.gcc-arm-embedded}";
}
