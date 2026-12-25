# Ninemu アーキテクチャ

対象: ファミコン〜Wii（Wii U は今回の範囲外。将来足せるよう機種レジストリは拡張可能にしておくが、UI/README で対応を謳わない）。
端末想定: iPad Pro M5。UI は日本語、既定色は青、Liquid Glass（iOS 26 の `glassEffect`、それ未満は ultraThinMaterial）。

## 構成

```
Ninemu (SwiftUI)
├─ ホームメニュー   Wii U風（既定）/ Wii風 / 3DS風 / DS風 / GC風 / シンプル
│                   ゲームアイコングリッド、空き枠、時計、下部メニューバー
├─ ライブラリ       ROM/セーブ取り込み、機種判定、ファイルアプリ連携
├─ JIT層            状態判定（CS_DEBUGGED / P_TRACED）、StikDebug連携、
│                   内蔵JIT（ヘルパー拡張、準備中）、AppNext明示ON/OFF尊重
├─ 入力層           Joy-Conペア/単体・Proコン・タッチ・キーボード合算、
│                   キーマッピング（機種ごと＋ゲームごと）
├─ 音               自作シンセ音（カーソル/決定/戻る/起動/登場）、
│                   Documents/Sounds への配置で差し替え可能
└─ コア層           EmulatorCore プロトコルのアダプタ群（機種別モジュール）
```

## コア抽象化

- `EmulatorCore` プロトコル（load/start/pause/stop、セーブ、ステート、抽象ボタン入力）に各コアを適合させる。
- UI・ライブラリ・JIT層・入力層はコア実装の詳細を知らない。
- 機種情報（拡張子、JIT必要度、フォルダ名、テーマ）は `Console` レジストリに集約。新機種は case 追加＋アダプタ追加で済む。
- 描画は Metal 前提（コア側フレームを Metal テクスチャで受け取る形を想定）。

## JIT層

調査結果（2026-12-25、一次情報確認済み）に基づく設計:

- iOS では `MAP_JIT` 確保は通常 EPERM、`pthread_jit_write_protect_np` は iOS SDK に無い。**確保可否で判定しない。**
- 判定は `csops` の `CS_DEBUGGED`（認可済み）と `P_TRACED`（今アタッチ中）の2値。未認可ページの実行は即死するので実行プローブは認可完了後にのみ行う。
- iOS 26 TXM 環境（A15+/M2+）では、デバッガが触ったページだけ実行可。universal プロトコル（`brk #0xf00d`、x16=1 PrepareRegion / x16=0 Detach）で、必要なコード領域を**起動時に一括**認可する（GC/Wii は iCube 実績 288MB 級）。CS_DEBUGGED 確認前に brk を踏むと SIGTRAP 即死。
- 3経路:
  1. **外部 StikDebug**: `stikdebug://enable-jit?bundle-id=<id>&pid=<pid>&script-name=universal.js`（pid 必須、自前スクリプト同梱不要）。URL を開けた≠成功なので、復帰後に CS_DEBUGGED をポーリング検証する。
  2. **内蔵 JIT**（Built-in StikJIT）: ヘルパー拡張（appex）に MPL-2.0 の StikJIT XCFramework を埋め込み、RemotePairing トンネル越しに自プロセスへアタッチ。ペアリングファイル必須、ループバック VPN 必須（LocalDevVPN は App Store から削除され Clash Mi 方式へ移行中、StikJIT が通るか未確認）。直接インストール版限定。
  3. **AppNext ゲスト**: 拡張を作れないため内蔵 JIT は不可（LiveContainer の公式記載から類推）。AppNext 側の JIT 有効化に乗り、アプリは「来たら使う、来なければインタプリタ」の受動設計。明示 JIT OFF 時は StikDebug URL 発火・JIT待ち表示を一切出さない。
- ライセンス: StikDebug 本体は AGPL-3.0 のためコード・スクリプトを写さない。StikJIT は MPL-2.0 だが同梱 JS の権利表示は組み込み時に実ファイルで確認する。

## ROM / セーブ管理

配置（ファイルアプリから見える）:

```
Documents/
├─ Games/<機種>/    ROM
├─ Saves/<機種>/    セーブデータ
├─ Icons/<機種>/    抽出アイコンキャッシュ
└─ Sounds/          差し替えメニュー音（cursor/decide/back/launch/startup）
```

セーブ形式（機種別）:

| 機種 | 形式 | 備考 |
|---|---|---|
| FC/SFC/GB/GBC/GBA/VB | .sav / .srm | バッテリーセーブ |
| N64 | .sav / .eep / .fla / .mpk | メモリーパック含む |
| DS | .sav / .dsv | |
| 3DS | .sav / title 別フォルダ | Azahar 形式に合わせる |
| GC | .gci（フォルダ方式、リージョン一致必須）/ .raw（カードイメージ） | Dolphin 形式 |
| Wii | .bin（SD経由セーブ）/ NAND ツリー | Dolphin 形式、BootMii nand.bin 全体取り込みも可 |

BIOS/key は同梱しない。必要な機種では「任意ファイル配置 UI」だけ用意する（GC IPL・Wii NAND/keys は無くても起動可、という Dolphin の事実に基づく）。

## ゲームアイコン

ホームメニューにゲーム1本ごとのアイコンを表示する。

- 抽出できる機種は ROM 内蔵バナー/アイコンを使う（DS/3DS のアイコン、GC/Wii のバナー等。方式はコア実装時に確定し、結果を `Documents/Icons/` にキャッシュ。ROM は読むだけで書き換えない）。
- 取れない機種はタイトル文字＋機種カラーの生成アイコン。
- タップで起動画面（はじめるボタン）、長押しでセーブ取り込み・削除。空き枠も表示する。

## 入力

- Joy-Con ペア／単体L／単体R、Proコン、タッチ、キーボード。全コントローラーを合算し、単体でも動く。
- キーマッピング: 機種ごと＋ゲームごとのプロファイル。物理入力ごとに任意アクションを割り当て可能。
- 特殊アクション: 振る（Wiiリモコン/ヌンチャク）、傾ける、ポインター（タッチ既定／ジャイロ選択可／中央へ）、吹く（DS/3DS マイク代用）、蓋の開閉（DS）、ステートセーブ/ロード、倍速（押してる間／トグル切替）、メニュー。

既定マッピング（抜粋）:

| 入力 | 共通 | Wii | DS/3DS |
|---|---|---|---|
| Joy-Con A/B/X/Y | A/B/X/Y | A/B/X/Y | A/B/X/Y |
| Joy-Con L/R/ZL | L/R/ZL | L/R/ZL | L/R/ZL |
| Joy-Con ZR | ZR | **振る（リモコン）** | **吹く** |
| Joy-Con SL | — | 振る（ヌンチャク） | 蓋の開閉 |
| Joy-Con SR | — | ポインター中央 | — |
| 画面タッチ | — | **ポインター（ドラッグ移動）** | タッチペン |
| 画面タップ | — | A | タップ |
| Joy-Con ＋/− | スタート/セレクト | スタート/セレクト | スタート/セレクト |

## 倍速

- 等速 / 2倍 / 3倍 / 4倍を画面ボタン（ホーム下部）とキーマッピング（押してる間だけ倍速／トグル切替）の両方で変更できる。
- 対応速度はコアごと（`EmulatorCore.supportedSpeeds` / `setSpeed(multiplier:)`）。重い機種は上限が下がる場合がある。
- 倍速時の音声は設定で選択: ミュート（既定）/ ピッチ維持 / そのまま。

## 段階ロードマップ

1. **骨組み（0.1.0）**: ホームメニュー、取り込み、JIT状態判定＋StikDebug連携、キーマッピング、CI。
2. **軽い機種**: GB/GBC/GBA/FC/SFC を libretro 系コアで実装（JIT不要で実用）。アイコン抽出・セーブ互換をここで固める。
3. **N64 / DS**: JIT推奨コア。吹く・蓋など特殊入力を接続。
4. **GC / Wii**: iCube（Dolphin fork）の `PVlibDolphin.xcframework` 方式でコア埋め込み。まず Cached Interpreter（JITなし）で起動・セーブ取り込みを通し、次に JIT 認可（288MB級一括）を接続。
5. **3DS**: Azahar 系。JIT・メモリ上限の実機検証が前提。
6. **内蔵 JIT**: 直接インストール版限定でヘルパー拡張を追加。AppNext ゲストでは外部経路を維持。

ライセンス全体像: Dolphin/iCube は GPLv2+（集約として GPLv3 互換）。コアを取り込むと Ninemu 全体が GPLv3 互換配布になるため、本体も最初から GPL-3.0-or-later で公開する。他コアとの衝突は docs/cores.md で確認する。
