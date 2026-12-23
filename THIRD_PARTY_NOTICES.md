# Dependencies and asset provenance

The iPhone application has no third-party Swift packages or bundled third-party model weights. It uses Apple's system frameworks under the Apple SDK agreements. The application icon, illustrated simulator scene, synthetic pixel fixtures and test annotations were authored for this repository; fixture annotations identify CC0-1.0 for test-fixture reuse. No stock or private photographs were downloaded.

Python tools are development-only and are not embedded in the iPhone application: Pillow (HPND), tree-sitter and tree-sitter-swift (MIT), openstep-parser (BSD-3-Clause). Consult each installed distribution's license for exact terms. The Linux Swift toolchain used for portable tests is external build tooling, not part of the shipped app. Framework models and system voices are supplied by Apple; their availability is controlled by iOS.
