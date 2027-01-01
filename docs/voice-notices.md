# Voice licensing materials

[Component inventory](third-party.md) · [Notice sources and SHA-256 digests](licenses/voice/sources.json) · [Voice build manifest](../Sources/Apps/Voice/manifest.json)

The Voice build copies [these files](licenses/voice/) to `Contents/Resources/Licenses/voice` before the outer app is signed. The index identifies the source of each notice. Its `ref` and optional `commit` locate the upstream material. The `sha256` digest covers the packaged text. For excerpts, `sourceSha256` covers the reference header and `extraction` describes the selected lines.

The revisions below identify notice sources or build recipe references. The exact source trees, headers and local modifications used to compile the helper have not been established for all components.

| Notice source or recipe reference | Local materials |
| --- | --- |
| sherpa-onnx v2.0.1, kaldi-decoder v0.3.0, kaldi-native-fbank v1.22.4 | [Apache License 2.0](licenses/voice/sherpa-onnx-LICENSE.txt) |
| Microsoft ONNX Runtime v1.28.2 | [MIT license](licenses/voice/onnxruntime-LICENSE.txt) and [upstream third-party notices](licenses/voice/onnxruntime-ThirdPartyNotices.txt) |
| KISS FFT febd4ca | [Copyright notice](licenses/voice/kissfft-COPYING.txt) and [BSD-3-Clause terms](licenses/voice/kissfft-LICENSES-BSD-3-Clause.txt) |
| kaldifst v1.8.0 | [Legal notices and Apache License 2.0](licenses/voice/kaldifst-LICENSE.txt) |
| OpenFst v1.8.5-2026-07-09 and v1.8.5-2026-04-10 | [Copyright notice](licenses/voice/openfst-COPYING.txt), [authors](licenses/voice/openfst-AUTHORS.txt) and [Apache License 2.0](licenses/voice/sherpa-onnx-LICENSE.txt) |
| simple-sentencepiece v0.7 | [Apache License 2.0](licenses/voice/simple-sentencepiece-LICENSE.txt) |
| Darts-clone and the global ThreadPool in the simple-sentencepiece reference headers | [Darts BSD-2-Clause](licenses/voice/Darts-BSD-2-Clause.txt) and [ThreadPool zlib](licenses/voice/ThreadPool-zlib.txt) |
| Howard Hinnant date, reference header from tag v3.0.1 | [MIT notice with the header authors](licenses/voice/date-MIT.txt) |
| nlohmann/json, two ABI markers in the helper | [3.11.3 MIT](licenses/voice/nlohmann-json-3.11.3-MIT.txt) and [3.12.0 MIT](licenses/voice/nlohmann-json-3.12.0-MIT.txt) |
| utf8proc v2.12.0 | [License and Unicode data notices](licenses/voice/utf8proc-LICENSE.md) |

## Remaining checks before binary distribution

The arm64 Voice 1.3.1 candidate was checked against a local rebuild with a matching machine-code section. The link map belongs to that rebuild. The following gaps remain.

1. Obtain the Eigen headers, include paths, revisions and patches for both sherpa-onnx and ONNX Runtime. Both contribute Eigen code in the map. Their Eigen revisions could differ.
2. Identify the build options, patches and sources of the ONNX Runtime library bundled with sherpa-onnx. Both local libraries report 1.28.2 and commit prefix `33ca96282`. Comparing archive members by content, 831 objects matched out of 836 bundled and 844 reference objects. Five same-name objects differed and eight were present only in the reference. Check the bundled build for additional notices.
3. Verify the actual headers used for date, nlohmann/json, Darts and ThreadPool. ABI markers alone cannot establish exact header contents. Resolve the [OpenFst revision](third-party.md#static-library-inputs) from the build inputs. The two candidate revisions have identical COPYING and AUTHORS files.
4. Verify the remaining dependencies, including the Kaldi components, and document how recipients can obtain the corresponding sources and patches. Check the final signed ZIP for the applicable notices.
5. [GigaAM and Parakeet](../Sources/Modules/Voice/UI/VoiceTypes.swift) are separate runtime downloads. Their conversion provenance, model license texts and attribution requirements fall outside this collection. Check them separately before redistributing the models.
