# Ninemu コア候補表

調査日: 2026-12-25。GitHub API（license / pushed_at）と公式ドキュメント・README・ソース実ファイルで確認。「未確認」は実機実測や本文精査がまだのもの。

## 採用候補

| 機種 | 採用候補 | ライセンス | 最終更新 | JIT要否 | 統合方法 |
|---|---|---|---|---|---|
| FC | libretro/libretro-fceumm（精度優先は libretro/nestopia） | GPL-2.0 | 2026-12-25 | 不要 | libretroコアを個別framework同梱 |
| SFC | libretro/bsnes（Snes9xは非商用限定ライセンスでGPL非互換のため避ける） | GPL-3.0-or-later | 2026-09-04（上流2026-12-09） | 不要 | libretroコア |
| GB/GBC | libretro/gambatte-libretro | GPL-2.0 | 2026-12-18 | 不要 | libretroコア |
| GBA | mgba-emu/mgba（libretro版 libretro/mgba） | MPL-2.0 | 2026-12-25 | 不要 | libretroコア／ネイティブライブラリ |
| N64 | libretro/mupen64plus-libretro-nx | GPL-2.0 | 2026-11-24 | 任意（dynarecで高解像度・安定。なしでもM5で相当数実用見込み・未実測） | libretroコア |
| DS | melonds-emu/melonDS 上流をネイティブ統合（libretro版は旧系統） | GPL-3.0 | 2026-12-10 | 任意（インタプリタでも実用見込み） | ネイティブライブラリ（CMake、サブモジュール） |
| 3DS | azahar-emu/azahar（Citra後継）。iOS層は Folium / Bifold / Neroli 等のforkを参考に自前 | GPL-3.0 | 2026-12-24 | 任意（FastInterpでJITなしフルスピード公式発表。M5未実測） | ネイティブC++ライブラリ＋iOSパッチ層 |
| GC/Wii | Provenance-Emu/iCube（Dolphin fork、Metal、iOS 17+） | GPLv2+（集約GPLv3互換） | 2026-12-25 | 不要で起動可（Cached Interpreter既定）。重いWiiはJIT必須級 | PVlibDolphin.xcframework 方式でコア埋め込み（pin更新運用） |
| VB | libretro/beetle-vb-libretro | GPL-2.0 | 2026-12-03 | 不要 | libretroコア |

補足:
- 本家 dolphin-emu/dolphin に iOS 公式ビルドは無い。iOS層・Metal・TXM対応は iCube 経由が前提。
- Delta（AGPL-3.0）/ Manic EMU（AGPL-3.0）のコード流用は全体を AGPL 化するため、参考に読むだけにする。
- Provenance 本体はコアの XCFramework 化・JIT 要否分類など運用知見の参考になる。
- iOS では署名されていない dylib を後から読み込めないため、全コアはアプリバンドルに同梱して一緒に署名する。静的リンク全部入りは `retro_*` シンボル衝突のため、コアごとに framework 分離する。

## セーブ形式

| 機種 | 形式 | インポート時の注意 |
|---|---|---|
| FC/SFC/GB/GBC/VB | .srm（生SRAM） | 他エミュの .sav と中身は概ね互換・リネーム可。GB RTCは .rtc 併記 |
| GBA | .sav / .srm | 生セーブ、リネーム互換 |
| N64 | libretro版は結合 .srm（296,960バイト固定） | .eep/.sra/.fla/.mpk 分離形式からの変換が必要 |
| DS | .sav / .dsv（libretro版 .srm と中身同一） | DSiWare は .public.sav 等 |
| 3DS | sdmc/NAND ディレクトリ構造（タイトルID配下 savedata） | フォルダ単位コピー |
| GC | .gci（フォルダ方式、リージョン一致必須）/ .raw（カードイメージ） | Dolphin 形式 |
| Wii | .bin（SD経由）/ NANDツリー | BootMii nand.bin 全体取り込みも可 |

ステートセーブは全機種ともコア・バージョン依存で互換を約束しない（自アプリ内形式として扱う）。

BIOS/key は同梱しない。GC IPL・Wii NAND/keys は任意（無くても起動可）。DS DSiモードや 3DS 暗号化形式など、必要な場合のみ「任意ファイル配置 UI」で受け付ける。

## ライセンス方針

- Ninemu 本体は最初から **GPL-3.0-or-later** で公開する。GPL コアを取り込んで配布する時点で対応ソース提供義務が発生し、dylib 分離でも同一アプリ配布では全体が GPL 条件を満たす必要があるのが一般的解釈のため。
- Snes9x（非商用限定）は混ぜない。AGPL コード（Delta/Manic/StikDebug）は写さない。
- mGBA（MPL-2.0）はファイル単位コピーレフトで扱いやすい。
- 未確認: GPL-2.0 表記コア各々の「or-later」可否。本文精査のうえ、GPL-3.0 コアとの同一バイナリ可否を最終判断する。
- StikJIT（MPL-2.0）同梱 JS の権利表示は組み込み時に実ファイルで確認する。

## Wii U 参考メモ（今回対象外）

77emul/77U-BETA・MeloCafe・EspressU・MuffinEMU はいずれも Cemu 系（MPL-2.0、Metal）。将来足す場合は同じ JIT 層に Cemu 系コアを接続する形で再評価する。今回のロードマップには入れない。
