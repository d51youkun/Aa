# セーブデータ インポート／エクスポート対応表

目標: 全機種対応。形式自動判定、サイズ変換、他エミュからの移行、エクスポートも同じ表で扱う。
未対応・要注意形式は理由を明記する。ステートセーブは全機種ともコア・バージョン依存のため「互換を約束しない」（自アプリ内形式）。

| 機種 | 対応形式 | 判定・変換 | 移行元 | 備考 |
|---|---|---|---|---|
| FC | .sav / .srm | 生SRAM。拡張子正規化 | FCEUX / Nestopia / libretro | FDS セーブは別形式のため要確認 |
| SFC | .sav / .srm / .rtc | 生SRAM＋RTC併記 | Snes9x / bsnes / libretro | RTC搭載タイトルは両ファイル必要 |
| GB/GBC | .sav / .srm / .rtc | 生SRAM＋RTC | Gambatte / mGBA / Delta | |
| GBA | .sav / .srm | 生セーブ（EEPROM/SRAM/Flash サイズ自動判定、不足分はパディング） | mGBA / VBA-M / Delta | サイズ違いは変換処理で吸収 |
| N64 | .eep / .sra / .fla / .mpk / 結合.srm | libretro結合形式（296,960B固定）⇄分離形式の相互変換を実装 | Mupen64Plus / Project64 / Delta | 変換テーブルはコア実装時に検証 |
| DS | .sav（各種サイズ）/ .dsv | サイズから種別判定（EEPROM/Flash/NAND）、.dsv はヘッダ除去 | melonDS / DeSmuME / Delta | DSiWare は .public.sav 等 |
| 3DS | セーブフォルダ（savedata）/ extdata | タイトルID配下へフォルダ単位コピー。単一 .sav 形式は存在しないためフォルダ取り込みUIを用意 | Azahar / Citra / 実機SD | 暗号化セーブは復号済みのみ（key同梱なし） |
| GC | .raw（メモリーカード全体）/ .gci（個別） | リージョン（JAP/USA/EUR）一致必須。raw⇄gci は Dolphin のメモリーカード管理相当を実装 | Dolphin / iCube | |
| Wii | data.bin（SD経由）/ NANDセーブフォルダ / nand.bin全体 | タイトルIDで配置。data.bin は Dolphin Import Wii Save 相当 | Dolphin / iCube / 実機 | 署名付き形式の検証はコア側 |
| VB | .sav / .srm | 生SRAM | Mednafen / libretro | |

エクスポート: 上記形式で書き出し可能にする（他エミュへ戻せる形を正とする）。
取り込みUI: 機種画面「セーブを取り込む」＋ゲーム長押し「セーブを取り込む」。自動判定できない拡張子（.bin/.sav等）は機種選択を必須にする。
