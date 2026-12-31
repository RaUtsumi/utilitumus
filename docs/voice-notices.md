# Voice licensing materials

[Component inventory](third-party.md) · [Verified source files and SHA-256 digests](licenses/voice/sources.json) · [Voice build manifest](../Sources/Apps/Voice/manifest.json)

This directory collects upstream texts for the Voice recognition helper. Its build uses the [sherpa-onnx v2.0.1 macOS arm64 release](https://github.com/k2-fsa/sherpa-onnx/releases/tag/v2.0.1). The other versions below come from upstream build recipes. Their presence in the final executable still needs confirmation.

Each file was retrieved from the upstream commit recorded in the source index and checked against the size and Git blob ID in that commit's tree. Files with identical bytes share one local copy. The source index records both OpenFst candidates and all projects using the same Apache license text.

| Upstream project and revision | Local materials |
| --- | --- |
| sherpa-onnx v2.0.1, kaldi-decoder v0.3.0, kaldi-native-fbank v1.22.4 | [Apache License 2.0](licenses/voice/sherpa-onnx-LICENSE.txt) |
| Microsoft ONNX Runtime v1.28.2 | [MIT license](licenses/voice/onnxruntime-LICENSE.txt) and [upstream third-party notices](licenses/voice/onnxruntime-ThirdPartyNotices.txt) |
| KISS FFT febd4ca | [Copyright notice](licenses/voice/kissfft-COPYING.txt) and [BSD-3-Clause terms](licenses/voice/kissfft-LICENSES-BSD-3-Clause.txt) |
| kaldifst v1.8.0 | [Legal notices and Apache License 2.0](licenses/voice/kaldifst-LICENSE.txt) |
| OpenFst v1.8.5-2026-07-09 and v1.8.5-2026-04-10 | [Copyright notice](licenses/voice/openfst-COPYING.txt), [authors](licenses/voice/openfst-AUTHORS.txt) and [Apache License 2.0](licenses/voice/sherpa-onnx-LICENSE.txt) |
| simple-sentencepiece v0.7 | [Apache License 2.0](licenses/voice/simple-sentencepiece-LICENSE.txt) |
| utf8proc v2.12.0 | [License and Unicode data notices](licenses/voice/utf8proc-LICENSE.md) |

## Remaining checks before binary distribution

1. Confirm the actual build inputs and retained libraries against the arm64 archive and final helper. The [OpenFst recipes](third-party.md#static-library-inputs) reference different revisions. Their notice files match byte for byte.
2. Compare Microsoft's notices with the packaged ONNX Runtime build used by sherpa-onnx. Identify any additional dependencies, patches, attribution files or applicable NOTICE entries present in the actual distribution.
3. Include the applicable texts and any additional notices in the release package. Verify that recipients can access them and the corresponding source materials. This directory alone does not add files to an app or ZIP.
4. [GigaAM and Parakeet](../Sources/Modules/Voice/UI/VoiceTypes.swift) are separate runtime downloads. Their conversion provenance, model license texts and attribution requirements fall outside this collection. Check them separately before redistributing the models.
