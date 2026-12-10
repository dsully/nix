{
  lib,
  fetchFromGitHub,
  ffmpeg-headless,
  postgresql,
  python3Packages,
}:
python3Packages.buildPythonApplication (finalAttrs: rec {
  pname = "keystone";
  version = "0.1.13";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "seeARMS";
    repo = "keystone";
    tag = "v${finalAttrs.version}";
    hash = "sha256-t3bYQUCJXQOJ1mAojMbEJceJ51+EgRKeBwn22a3roPA=";
  };

  build-system = [python3Packages.setuptools];
  dependencies = with python3Packages; [
    aiohttp
    cryptography
    numpy
    onnxruntime
    openvino
    pillow
    pyyaml
    tokenizers
  ];

  # The OpenVINO probe calls Python directly, bypassing the entry point's import paths.
  makeWrapperArgs =
    ["--prefix" "PATH" ":" (lib.makeBinPath [ffmpeg-headless postgresql])]
    ++ ["--prefix" "PYTHONPATH" ":" (python3Packages.makePythonPath [python3Packages.openvino])];

  pythonImportsCheck = ["keystone" "openvino"];

  meta = {
    description = "Local AI Key and AI Port for UniFi Protect";
    homepage = "https://github.com/seeARMS/keystone";
    license = lib.licenses.asl20;
    mainProgram = pname;
    platforms = lib.platforms.linux;
  };
})
