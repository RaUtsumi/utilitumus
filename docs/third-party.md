# Third-party components

[Project overview](../README.md) · [Build from source](build-from-source.md) · [Utilitumus license](../LICENSE)

This inventory distinguishes source history, build inputs and downloadable models. The links identify upstream terms. A release still needs the applicable license texts and notices packaged with it.

## System Load and lambscape

[System Load](../Sources/Modules/Load/Native) implements process, memory and session analysis in Swift. The [session rules](../Sources/Modules/Load/Native/Sessions/SessionsBuilder.swift) and other source comments credit lambscape.

The historical `Vendor/lambscape/VERSION` in Utilitumus commit `38a5305c4ba4278200ce4da2c8f6b597b865a709` identifies [lambscape commit be40ed2](https://github.com/RaUtsumi/lambscape/tree/be40ed2c7eb5d629c6b819f3ec1a105912e5fcaf). The historical license and the [upstream MIT license](https://github.com/RaUtsumi/lambscape/blob/be40ed2c7eb5d629c6b819f3ec1a105912e5fcaf/LICENSE) have the same Git blob ID, `d14e37a6e556ac1f791fc0bd6570de1ac700d862`.

The current build no longer bundles that Python snapshot. Preserve its copyright and permission notice with copies or substantial portions of the original software. Include the [complete upstream MIT license](licenses/lambscape-MIT.txt) in the attribution materials for System Load. The historical revision establishes provenance without establishing how much original expression remains in the Swift implementation.

## Voice and sherpa-onnx

[Collected license texts and their provenance](voice-notices.md) are copied to the Voice bundle under `Contents/Resources/Licenses`.

[Voice](../Sources/Apps/Voice/manifest.json) links static libraries into the [recognition helper](../Sources/VoiceHelper/main.c). [fetch-sherpa.sh](../scripts/fetch-sherpa.sh) pins [sherpa-onnx v2.0.1](https://github.com/k2-fsa/sherpa-onnx/releases/tag/v2.0.1), commit `af2d8d81dbfa61c4cea4c568da78f3982edca005`. The [tagged license](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.1/LICENSE) is Apache-2.0. The tagged source tree has no top-level NOTICE file.

| Input | Evidence checked against the local script |
| --- | --- |
| `sherpa-onnx-v2.0.1-osx-arm64-static-lib.tar.bz2` | The SHA-256 in [GitHub release metadata](https://api.github.com/repos/k2-fsa/sherpa-onnx/releases/tags/v2.0.1) matches the pin. The local archive matched the pin. It contained 13 static libraries and no separate LICENSE, NOTICE or COPYING file. The Voice manifest lists 11 of them, excluding the C++ API and PortAudio archives. |
| [C API header](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.1/sherpa-onnx/c-api/c-api.h) | The SHA-256 of the tagged header matches the pin. |

### Static library inputs

These are the upstream build recipes associated with the libraries in the Voice manifest. They describe candidate versions. Confirm the actual inputs to the released arm64 archive and the components retained in the final helper before publishing a binary.

| Component and role | Recipe | License and notices to collect |
| --- | --- | --- |
| sherpa-onnx C API and recognition core | [v2.0.1](https://github.com/k2-fsa/sherpa-onnx/tree/v2.0.1) | [Apache-2.0](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.1/LICENSE) |
| ONNX Runtime inference | [macOS arm64 static package 1.28.2](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.1/cmake/onnxruntime-osx-arm64-static.cmake) | Check the packaged build against Microsoft's [MIT license](https://github.com/microsoft/onnxruntime/blob/v1.28.2/LICENSE) and [third-party notices](https://github.com/microsoft/onnxruntime/blob/v1.28.2/ThirdPartyNotices.txt). |
| Kaldi decoder | [v0.3.0](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.1/cmake/kaldi-decoder.cmake) | [Apache-2.0](https://github.com/k2-fsa/kaldi-decoder/blob/v0.3.0/LICENSE) |
| Kaldi native filter bank | [v1.22.4](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.1/cmake/kaldi-native-fbank.cmake) | [Apache-2.0](https://github.com/csukuangfj/kaldi-native-fbank/blob/v1.22.4/LICENSE) |
| KISS FFT signal processing | [febd4ca](https://github.com/csukuangfj/kaldi-native-fbank/blob/v1.22.4/cmake/kissfft.cmake) | Retain [copyright and attribution](https://github.com/mborgerding/kissfft/blob/febd4caeed32e33ad8b2e0bb5ea77542c40f18ec/COPYING) with the [BSD-3-Clause terms and disclaimer](https://github.com/mborgerding/kissfft/blob/febd4caeed32e33ad8b2e0bb5ea77542c40f18ec/LICENSES/BSD-3-Clause). |
| kaldifst finite-state operations | [v1.8.0](https://github.com/k2-fsa/kaldi-decoder/blob/v0.3.0/cmake/kaldifst.cmake) | [Legal notices and Apache-2.0](https://github.com/k2-fsa/kaldifst/blob/v1.8.0/LICENSE) |
| OpenFst and FST archives | [sherpa-onnx recipe](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.1/cmake/openfst.cmake) and [kaldifst recipe](https://github.com/k2-fsa/kaldifst/blob/v1.8.0/cmake/openfst.cmake) differ | Both [v1.8.5-2026-07-09](https://github.com/csukuangfj/openfst/blob/v1.8.5-2026-07-09/COPYING) and [v1.8.5-2026-04-10](https://github.com/csukuangfj/openfst/blob/v1.8.5-2026-04-10/COPYING) identify Apache-2.0. Verify which revision was linked. |
| simple-sentencepiece tokenization | [v0.7](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.1/cmake/simple-sentencepiece.cmake) | [Apache-2.0](https://github.com/pkufool/simple-sentencepiece/blob/v0.7/LICENSE) |
| utf8proc Unicode processing | [v2.12.0](https://github.com/k2-fsa/sherpa-onnx/blob/v2.0.1/cmake/utf8proc.cmake) | Keep the [complete license file](https://github.com/JuliaStrings/utf8proc/blob/v2.12.0/LICENSE.md), including the original authors' notices and Unicode data terms. |

### Before distributing Voice

1. Match the release archive, upstream build records and final link inputs. Check for additional bundled dependencies, modifications and NOTICE files, including those in the ONNX Runtime package.
2. Include the [Apache 2.0 license](https://www.apache.org/licenses/LICENSE-2.0) and follow section 4. Mark modified upstream files, retain relevant notices in distributed source and reproduce applicable NOTICE attributions when supplied. Preserve the MIT, BSD and Unicode notices identified above for the components shipped.
3. Verify that recipients can read the notices in the distributed package. Check the corresponding source and build materials against [GPLv3 section 6](../LICENSE) for the actual distribution method. This inventory alone does not establish compliance.
4. Treat speech models separately. [VoiceTypes.swift](../Sources/Modules/Voice/UI/VoiceTypes.swift) lists GigaAM v3 and Parakeet v3 as optional runtime downloads. Their model terms, conversion provenance and attribution requirements have not been verified here. Review those specific artifacts before bundling or mirroring them.
