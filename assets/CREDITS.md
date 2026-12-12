# A Simple Chess ...Maybe — credits

The meshes, room geometry, shaders and layout were created for this project. See tools/author_scene.py and tools/carving.py. The ink setting uses original world-space ridges and procedural shading. The legacy generated image in the source tree is excluded from the playable package.

The second chapter's counter, drawer cabinets, caretaker, sleeve buttons, repaired pawns and layered tickets are original offline-authored resources from tools/author_lost_found.py. Real-object references and adopted observations are documented in docs/evidence/v04/ART_REFERENCES.md; reference photographs are not included in the game. No image API was called for this release.

- Noto Sans SC by Google and Noto contributors. Original project font. SIL Open Font License 1.1, see OFL.txt.
- Noto Serif CJK SC SemiBold 2.003, © 2017–2024 Adobe. DisplaySC.otf is a glyph subset made using fontTools 4.61.1. SIL Open Font License 1.1, see OFL.txt. [Source](https://github.com/notofonts/noto-cjk/blob/main/Serif/OTF/SimplifiedChinese/NotoSerifCJKsc-SemiBold.otf). Original SHA-256 d627b53dbcde61e07de1498d2623a8b287f78585ffbc90cc0618d0caaa2ed6b0.
- Godot Engine. MIT. See GODOT-LICENSE.txt and GODOT-THIRD-PARTY.txt in the release.
- python-chess 1.11.2. GPL-3.0+. Development-only independent rule oracle. Not shipped.
- Offline KBN/K distances were computed from Ronald de Man's Syzygy data via the Lichess mirror. Hashes are in data/kbnk_provenance.json. The extraction used MIT-licensed Fathom. See FATHOM-LICENSE.txt. No Fathom executable or Python dependency in the game.

- Ink chess pieces and brush material are original procedural meshes and shading. Only the cannon carries a red seal.
- The offline king-and-rook table is computed locally by tools/make_rook_table.py by reverse traversal of legal positions.

No music, audio effects or voice assets.
