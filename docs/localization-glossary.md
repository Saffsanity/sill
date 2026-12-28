# The glossary of Sill's translations

One section a language: the tone, the punctuation, Sill's own words, Apple's words, and what a reviewer should look at
first. A sentence marked "needs review" in the String Catalogs is a draft that no native speaker has read yet; a
reviewer who has read it sets it to "translated" (docs/DEVELOPMENT.md, "Adding a language, or finishing one"). The
names that stay English in every language: Sill, Sill Camera, Sill Microphone, Sill Folder, Sill Recordings, Removed
from Sill Folder, the app icons' names, and the keys as printed (esc, tab, ctrl, opt, cmd, shift).

Since 2026-12-28 Connection Test, the file card, the Sill Folder's notices and Unlock say their sentences whole, and no
sentence of the catalogs is left in English because its source joins it from pieces. What stays English on purpose is in `Tests/checks/localization/english.txt`
with why: Connection Test's All Figures, Copy Results and Stats for Nerds (figures and their names, so that a bug report
reads the same in every language), Sill.log, and what a Mac sends a device of any language (its answers to a key of the key row among
them, `MacKeyPolicy`).


## Words with an entry for each use

The same English, a word or a form of its own at each place (2026-12-25; the Key and the Comment in the table say which):

| English | Entries |
|---|---|
| Good, Fair, Poor | of the connection (the plain key), of a device or Mac, of the picture, of the internet |
| Automatic | Caps Lock (the plain key), Picture Smoothing, Refresh Rate |
| None | a Mac's group (the plain key), Picture Smoothing, Around the Camera, paired devices |
| Low, High; Medium | a Quality (the plain key; no Medium there), Picture Smoothing |
| Off | a switch (the plain key), Aa's text size, where there is room for three letters |
| Home | the group of Macs at home (the plain key), a controller's button |
| Mute | the switch (the plain key), F10, a controller's button |
| Recording | it records now (the plain key), the page in Settings |
| Starting… | Sill or its camera (the plain key), a recording |
| Test | the way back to the page (the plain key), the button that starts it |
| Window | the menu bar's menu (the plain key), the second line of Hold to Show Window Controls |
| smoothing | the picture's, Apple Pencil's lines' |
| a device | Sill Microphone hears it (the plain key), "On a device: …" |
| … Connected | one device by its name (the plain key), two or more |
| Shortcut, Desktop, Sleep, Undo, Redo, Paste, Save, Reload, Close, Look Up | the name (the plain key), the word on a key of the key row |
| Back | the back camera (the plain key), the page before (a key and the setup) |
| Controls | the third line of Hold to Show Window Controls (the plain key), the key that opens Control Center |
| Tab, Delete, Home | the key tab, the button, the Macs at home (the plain keys); a browser's tab, the key, a key and the home folder |
| Code | a pairing code (the plain key), the key row for people who write code |
| the Sill Folder | in a sentence (the plain key), as a place in a sync notice |
| this Mac, this iPad; the Mac, the iPad in Connection Test | who does it, to whom it is done, after "to", "on", "of" |
| ", " | a pause in the tour (the plain key), between the items of a list (ListSeparator) |

A word on a key has room for about 49 points at 10.5 points' size (a key is 44 wide, with 3 of air at each side, and the word
shrinks to 0.75 at most): eight Latin letters, four or five Chinese, Japanese or Korean ones. A longer one ends in "…". So
the key has a shorter true word where the name is long: German Ruhe, Regler, Wechsel, Befehl, Desktop, Widerruf, Nochmal;
Japanese 操作 (Control Center), 実行 (Shortcut), デスク (Desktop), Mac MIC; French Lancer, Contrôle; Spanish Despejar.

One entry on purpose: On and Off of Share Camera and Share Microphone are the switch's state, as VoiceOver says it, and
not the camera's; Allowed is the access that is allowed, whatever the permission; Direct, Wired and Remote are always
the connection. "Skipped" is worded without a gender.


## Japanese (ja)

Read from all 1,204 sentences of YoshiokaAsahi (#474), which stay as written but "Open now" (below). The rest, drafted on 2026-12-25,
follow these choices and are marked "needs review" in the catalogs. On 2026-12-26 the contributor went over a comparison of
all the drafts with the English (#711) and reworded 34 of them, which are "translated" now: their words below come before a draft's. On 2026-12-28 they
had read every Japanese draft as of 6ed71d31 (2026-12-26) and changed 16: those are "translated"; what is newer is a draft.

### Tone and form
- Polite form (です・ます) in sentences; requests end in 〜してください; a failure is 〜できませんでした.
- Titles, buttons and menu items are noun phrases or plain verbs without a full stop: 「録画を開始」「今すぐ確認」.
- "you/your" is left out; "your Mac" is just Mac, "this Mac" このMac, "this %@" この%@.
- A switch or button named inside a sentence stands in 「」: 「今すぐアップデート」をクリック.

### Punctuation and spacing
- Full-width 、。：（）「」？ ; the colon after a lead-in is ： with no space after it.
- No space between Japanese and Latin letters or digits: このMac, Sillの設定, 8台. A unit keeps its half-width
  space as in English: 8 MB, 60 fps, 120 Hz, 5 Mbps.
- Half-width digits. "…" stays the one character …; " · ", " — " and " › " stay as in the English.
- A placeholder touches its neighbours: %@のSill. Reordered placeholders are numbered (%2$@の%1$@).
- The gap between two joined sentences (the key "SentenceGap") is empty.

### Sill's own words
| English | Japanese |
|---|---|
| Mac / this Mac / the Mac | Mac / このMac / Mac |
| device | デバイス |
| pair, paired, not paired, pairing | ペアリング(する), ペアリング済み / ペアリングした, 未ペアリング |
| code | コード |
| Virtual Desktop / Virtual Display | 仮想デスクトップ / 仮想ディスプレイ |
| the bar / the key row / controls | バー / キーの列 / コントロール |
| picture (the stream on the device) | 映像 |
| stream, streaming | ストリーミング (the stream as a thing: ストリーム) |
| window / Desktop / Apps / Menus / Keyboard | ウインドウ / デスクトップ / App / メニュー / キーボード |
| Settings (Sill's, iOS's) / System Settings | 設定 / システム設定 |
| Permissions | アクセス権 |
| Remote Access | リモートアクセス |
| Direct Wireless Connection | ダイレクトワイヤレス接続 |
| Send Audio / Mute / sound | オーディオを送信 / 消音 / サウンド |
| Share Clipboard / Paste / Copy | クリップボードを共有 / ペースト / コピー |
| Share Camera / Share Microphone (new) | カメラを共有 / マイクを共有 |
| at home / away from home | 自宅 / 外出先 |
| Quality: Low, Efficient, Balanced, High, Extreme, Ultra, Pro | 低, 省データ, バランス, 高, 最高, ウルトラ, プロ |
| Resolution: Standard | 解像度：標準 |
| Full Screen / Minimize / Close | フルスクリーン / しまう / 閉じる |
| touch and hold / tap / swipe / pinch / drag | 長押し / タップ / スワイプ / ピンチ / ドラッグ |
| lock (the Mac) / lock (a modifier key) | ロック / 固定 |
| key (keyboard) / key (cryptography) | キー / 鍵 |
| link (the connection's capacity) | 回線 |
| record, recording, video | 録画 (sound: 録音), ビデオ |
| update / Update Now / nightly build / release | アップデート / 今すぐアップデート / ナイトリービルド / (正式)リリース |
| the tour / What’s New | ツアー / 新機能 |
| forget (a Mac) / remove | 削除 |
| Connection Test (new) | 接続テスト |
| Stats for Nerds (new) | 詳細統計情報 |
| Favorites (new) | お気に入り |
| Game Controller (new) | ゲームコントローラ |
| round trip (new) | 往復(時間) |
| Good, Fair, Poor of a connection | Poor is 悪い, as in Apple's Wireless Diagnostics (never 不良, a broken part) |
| the weak spot | ボトルネック (never 弱点) |
| minimized | しまったウインドウ (the windows); Dockにしまってあります (one window's state) |
| Last Used / Last Updated (a sort order) | 最近使った順 / 最近アップデートした順 |
| Now, beside "3 minutes ago" | たった今 |
| a controller's Share / View | 共有 / View |
| it couldn’t read or save it | ファイルを読み込めませんでした / 保存できませんでした: name what, or %@が reads as the thing itself |

Stay in English: Sill, Sill Camera, Sill Microphone, Sill Folder, Sill Recordings, Removed from Sill Folder, the app
icons' names (Original, Lifted, Windowsill …), Tailscale, AirDrop, FaceTime, GitHub, HDR, SDR, Retina, ProMotion, Aa,
and the keys as printed: esc, tab, ctrl, opt, cmd, shift (spoken: Command, Option, Control, Shift, Tab, Caps Lock).

### Apple's words
The contributor writes Apple's older style, and the drafts keep it so that one screen reads as one: App (today's macOS
and iOS say アプリ), ユーザ, ウインドウ, サムネール, ポインタ, スライダ, エンコーダ, コントローラ (no long-vowel mark), but ルーター.
Places named in the new sentences use the words of this Mac's macOS 27 resources: ログイン項目と機能拡張, カメラ機能拡張,
プライバシーとセキュリティ, 画面収録, アクセシビリティ, ローカルネットワーク, 低電力モード, おやすみモード, 音声入力, 入力ソース,
ファンクションキー, モバイル通信 / モバイルデータ通信, ホーム画面, パスコード, ゴミ箱, 輝度, 音量, Mission Control, アプリExposé.

### For a reviewer to look at first
- App or アプリ: the OS changed; all 1,971 sentences say App.
- ピクチャ・イン・ピクチャ (the contributor's) where today's OS writes ピクチャインピクチャ; 「他のAppからのペースト」 where it
  writes 「ほかのアプリからペースト」.
- "Open now" was 今すぐ開く (open at once) in #474; it is a heading over the apps that are open, so 開いているApp,
  and since 2026-12-28 現在開いているApp (the contributor's).
- New names of switches: 「映像いっぱいに表示」(Fill the Picture), 「ウインドウをデスクトップに表示」(Bring Windows to the
  Desktop), 「外出先でも高フレームレート」(High Frame Rate Away), 「滑らかな動き」(Even Motion, the contributor's), 「カメラを左右反転」(Mirror Camera).


## Simplified Chinese (zh-Hans)

From the 721 sentences of zkkzkk (#308; 12 are Wangnov's from #238), which stay as written. The drafts follow them.

- Tone: 你 (never 您); requests begin 请…; progress is 正在…; plain and short.
- Spacing: a space between Chinese and Latin letters, digits and placeholders (这台 Mac, 8 台设备, 在 %@ 上); none inside
  a few fixed turns the contributor writes without (已%@连接, 无法读取%@).
- Punctuation: full-width ，。：；（）？ and “ ” round the name of a switch or button; … and › and · as in the English.
  The gap between two joined sentences is empty.
- Mac 这台 Mac / 你的 Mac; device 设备; pair 配对, code 配对码, paired 已配对; the bar 栏, the key row 按键行, controls 控制;
  picture 画面, stream 串流, quality 画质, resolution 分辨率, frame rate 帧率; window 窗口, Desktop 桌面, Apps App,
  Menus 菜单; Virtual Desktop 虚拟桌面, Virtual Display 虚拟显示器; Settings 设置, Permissions 权限, Remote Access 远程访问,
  Direct Wireless Connection 无线直连, Send Audio 传送声音, Mute 静音, Share Clipboard 共享剪贴板; at home 在家 / 家中,
  away from home 不在家; tap 轻点, click 点按, touch and hold 按住, drag 拖移, swipe 轻扫, pinch 捏合; copy 拷贝, paste 粘贴,
  save 存储 (Apple's words); lock 锁定, Full Screen 全屏幕, minimize 最小化; update 更新, nightly build 每夜构建版本,
  release 发布版本; tour 导览; Beta 测试版; Low 低, Efficient 高效, Balanced 均衡, High 高, Pro 专业, Extreme 极致, Ultra 超高.
- New: Share Camera 共享相机, Share Microphone 共享麦克风, Connection Test 连接测试, Stats for Nerds 详细统计信息,
  Favorites 个人收藏, Game Controller 游戏控制器, recording 录制 / video 视频, Sync 同步, round trip 往返.
- English stays: Sill, Sill Camera, Sill Microphone, Sill Folder, Sill Recordings, the icons' names, cmd opt ctrl shift.
- Apple's words: the contributor's are those of macOS before 27 (辅助功能, 屏幕录制, 隐私与安全性) and the drafts keep them;
  this Mac's macOS 27 says 无障碍, 录屏, 隐私与安全. Places new to Sill use this Mac's words: 登录项与扩展, 相机扩展,
  录屏与系统录音, 低电量模式, 勿扰模式, 听写, 输入法, 功能键, 蜂窝网络 / 蜂窝数据, 主屏幕, 画中画, 可移除的宗卷, 调度中心, 程序坞, 访达,
  废纸篓, 面容 ID, 触控 ID, 隔空投送.
- For a reviewer: the three renamed places above; "main screen" of a Mac is 主显示器 so that it is not read as the Home
  Screen (主屏幕); a passcode is 锁屏密码 where a Mac's 密码 stands in the same sentence.


## Traditional Chinese (zh-Hant)

From the 462 sentences of Wangnov and Ternence Fan (#238) and the 77 of Raymond Hou, who uses Sill in Taiwan and went over
#238's (Wangnov/sill#2). Where he changed one of theirs, his stands. He marked his "needs review" himself, for a native
reading. On 2026-12-28 he named the ones he has read (seven he reworded, five of #238's, three he confirmed), which are
"translated"; the others keep that mark until he says so. The drafts were made from the Simplified Chinese ones:
characters by ICU's Hans-Hant, then Taiwan's words and #238's choices (a list of about 330 pairs), then read through
sentence by sentence, and once more in Raymond Hou's words.

- Tone 你; 「」 round a switch's or button's name; ⋯ (not …) at the end of a menu item or a progress line, as #238
  writes; Wi‑Fi with the English's own hyphen (no-break); a space between Chinese and Latin letters, digits and placeholders.
- Mac 這部 Mac; an iPhone or iPad named by kind 這台 %@; device 裝置 (一部裝置, 8 台裝置); pair 配對, code 配對碼;
  window 視窗, Desktop 桌面, Menus 選單, the bar 工具列, the key row 按鍵列, controls 控制項; picture 畫面, stream 串流,
  quality 畫質, resolution 解析度, frame rate 影格率; Settings 設定, Permissions 權限, Remote Access 遠端存取,
  Direct Wireless Connection 無線直連 (Raymond Hou, 2026-12-28, everywhere), Send Audio 傳送音訊, clipboard 剪貼板, copy 拷貝, paste 貼上; network 網路,
  internet 網際網路, address 位址, port 連接埠, keychain 鑰匙圈, key 金鑰; tap 點一下 ("Tap it to …" 點一下即可…), click
  按一下, swipe 滑動, scroll 捲動, trackpad 觸控式軌跡板, pointer 指標 (the text cursor 游標), with two fingers 兩指, USB cable
  USB 連接線; away from home 在外, or 遠端連線時 where it opens a sentence on what a device asks for; quit 結束, save 儲存,
  file 檔案, folder 檔案夾, video 影片; nightly build 每夜建置版, release 發行版本; Beta stays Beta, and is （測試版） where
  VoiceOver reads it after a name.
- Open is 打開, turn on and "is on" 開啟, as macOS has it (Ternence Fan). "Update Sill on %@ to …" 請先更新 %@ 上的 Sill，才能…;
  upright 直拿時, sideways 橫向; hover 懸停; Fair 普通; bring the controls back 再次顯示控制項.
- The qualities are Chinese since Raymond Hou's: 低, 省流量, 平衡, 高, 專業, 超高, 極致, in the order of the menu (#238 had left them
  English because the device's panel was). Picture Smoothing's choices: 無, 低, 中, 高.
- A row of System Settings is written exactly as macOS writes it, spaces too: 「從其他App貼上」, 「AirPlay接收器」.
- Apple's words from this Mac's macOS: 輔助使用, 螢幕錄影, 隱私權與安全性, 區域網路, 登入項目與延伸功能, 相機延伸功能,
  螢幕與系統錄音, 低耗電模式, 勿擾模式, 聽寫, 輸入方式, 功能鍵, 方向鍵, 變更鍵, 行動網路 / 行動數據, 主畫面, 鎖定畫面, 子母畫面,
  可卸除式卷宗, 指揮中心, Dock, Finder, 垃圾桶, Face ID, Touch ID, AirDrop, Caps Lock, Spotlight.
- For a reviewer: a converted draft can keep a mainland turn of phrase that nobody has caught; 工具列 for Sill's bar.


## German (de)

No contributor wrote German: all the sentences are drafts, marked "needs review".

- Tone: du, lower case, as Apple's German does; requests in the imperative (Tippe, Wähle, Schalte … ein); a state
  is said plainly (… ist an, … wurde gestoppt). Lowercase reasons that stand inside another sentence stay lowercase.
- Punctuation: „…“ round the name of a switch, button or pane; a no-break space before … (Apple's German:
  „Optionen …“); a colon is followed by a capital when a sentence follows; decimal comma; 1.000.
- Mac der Mac / dieser Mac / dein Mac; an iPhone or iPad named by kind: dieses %@; device Gerät; pair koppeln,
  Kopplung, gekoppelt; code Code; the bar Leiste, the key row Tastenreihe, controls Bedienelemente; picture Bild,
  stream streamen / Stream, quality Qualität, resolution Auflösung, frame rate Bildrate, refresh rate Bildwiederholrate;
  window Fenster, Desktop Schreibtisch, Apps, Menüs, Tastatur, Trackpad, Zeiger; Virtual Desktop Virtueller
  Schreibtisch, Virtual Display Virtuelles Display; Settings Einstellungen, Permissions Berechtigungen, Remote Access
  Fernzugriff, Direct Wireless Connection Direkte Drahtlosverbindung, Send Audio Audio senden, Mute Stumm, Share
  Clipboard Zwischenablage teilen, Share Camera Kamera teilen, Share Microphone Mikrofon teilen; at home zu Hause,
  away from home unterwegs; tap tippen, click klicken, touch and hold gedrückt halten, drag ziehen, swipe streichen,
  pinch auf- oder zuziehen; copy kopieren, paste einsetzen, save sichern; lock sperren (a modifier key: feststellen);
  Full Screen Vollbild; update aktualisieren / Update, nightly build Nightly-Build, release Release; record aufnehmen,
  video Video; Low Niedrig, Efficient Effizient, Balanced Ausgewogen, High Hoch, Extreme Extrem; Wi‑Fi WLAN.
- English stays: Sill, Sill Camera, Sill Microphone, Sill Folder, Sill Recordings, the icons' names, cmd opt ctrl shift.
- Apple's words, from this Mac's macOS: Systemeinstellungen, Datenschutz & Sicherheit, Bedienungshilfen,
  Bildschirmaufnahme, Aufnahme von Bildschirm & Systemaudio, Lokales Netzwerk, Anmeldeobjekte & Erweiterungen,
  Kameraerweiterungen, Stromsparmodus, Nicht stören, Feststelltaste, Eingabequelle, Funktionstasten, Mobilfunk /
  mobile Daten, Home-Bildschirm, Sperrbildschirm, Bild-in-Bild, Entfernbare Volumes, Spielecontroller, Schlüsselbund,
  Papierkorb, Ordner „Programme“, Bildschirmfreigabe, Natürliches Scrollen, Wahltaste, Befehlstaste, Umschalttaste.
- "the Mac" where no name is known, and "your Mac", are Mac without an article, as a Mac's name stands; in Connection
  Test this Mac and this iPad have their case. Picture Smoothing: Keine, Gering, Mittel, Stark (Glättung).
- For a reviewer: the tour's bold words are nouns or infinitives so that the pieces after them read as one sentence
  („Ziehen bewegt den Zeiger, Tippen klickt dort, wo er ist.“); „dieser Reihe“ for "this row" stands after "in".
- Need a photo (the plan's l10n-room): Einstellungen and Schreibtisch under the bar's icons (the plan measured 73 and
  68 pt in a 66 pt button), Wechsel and Mikro on the key row, Überspringen in the tour, Auf- oder Zuziehen as a
  gesture's name, Eingeschaltet lassen, Halten zeigt Fenstertasten (the Settings row measured in three lines).


## French (fr)

No contributor wrote French: all the sentences are drafts, marked "needs review".

- Tone: vous; requests in the imperative (Touchez, Choisissez, Activez); a state is said plainly.
- Typography: « … » with no-break spaces round the name of a switch or button where the sentence needs it; a
  no-break space before : and a narrow one before ; ? !; … attached; decimal comma; 1 000.
- Mac le Mac / ce Mac / votre Mac; an iPhone or iPad named by kind: cet %@ (both begin with a vowel sound), l’%@;
  device appareil; pair jumeler, jumelage, jumelé; code; the bar la barre, the key row la rangée de touches, controls
  commandes; picture image, stream diffuser / diffusion / flux, quality qualité, resolution résolution, frame rate
  fréquence d’images (i/s for fps); window fenêtre, Desktop Bureau, Apps, Menus, Clavier, Trackpad, pointeur;
  Virtual Desktop Bureau virtuel, Virtual Display Écran virtuel; Settings Réglages, Permissions Autorisations, Remote
  Access Accès à distance, Direct Wireless Connection Connexion sans fil directe, Send Audio Envoyer l’audio, Mute
  Couper le son, Share Clipboard Partager le presse-papiers, Share Camera Partager la caméra, Share Microphone
  Partager le micro; at home à domicile, away from home en déplacement; tap toucher, click cliquer, touch and hold
  toucher longuement (maintenir in titles), drag faire glisser, swipe balayer, pinch pincer; copy copier, paste
  coller, save enregistrer; lock verrouiller; Full Screen Plein écran, minimize réduire; update mettre à jour,
  nightly build version nocturne, release version (publiée); record enregistrer, video vidéo; Low Faible, Efficient
  Efficace, Balanced Équilibrée, High Élevée, Extreme Extrême.
- English stays: Sill, Sill Camera, Sill Microphone, Sill Folder, Sill Recordings, the icons' names, cmd opt ctrl shift.
- Apple's words, from this Mac's macOS: Réglages Système, Confidentialité et sécurité, Accessibilité, Enregistrement de
  l’écran (et des sons du système), Réseau local, Ouverture et extensions, Extensions de caméra, mode Économie
  d’énergie, Ne pas déranger, Dictée, Verr. maj., méthode de saisie, touches de fonction, données cellulaires, écran
  d’accueil, écran verrouillé, Image dans l’image, Volumes amovibles, Manettes de jeu, trousseau, coupe-feu, Corbeille,
  dossier Applications, Partage d’écran, Défilement naturel, Moniteurs, suspension d’activité.
- For a reviewer: the camera is la caméra where a Mac uses it as a webcam and l’appareil photo where iOS's own
  permission is named; the qualities are feminine (qualité), Picture Smoothing's choices masculine (lissage: Aucun,
  Faible, Moyen, Fort); "the Mac" where no name is known is votre Mac, which can follow de and à; the tour's bold words are infinitives (Faire glisser déplace le pointeur…).
- Need a photo: Réglages and Bureau fit the bar; Changer and Micro on the key row; Maintenir pour afficher les
  commandes de fenêtre (the Settings row measured in three lines); Mettre à jour maintenant on a button.


## Spanish (es)

No contributor wrote Spanish: all the sentences are drafts, marked "needs review". Written as Apple's "es"
(Spain), in words a reader in Latin America also follows.

- Tone: tú; requests in the imperative (Toca, Elige, Activa); a result in the perfect (No se ha podido…).
- Punctuation: “ ” round the name of a switch or button where the sentence needs it; ¿ ? and ¡ !; … attached;
  decimal comma; 1.000.
- Mac el Mac / este Mac / tu Mac; an iPhone or iPad named by kind: este %@, el %@; device dispositivo; pair enlazar,
  enlace, enlazado; code código; the bar la barra, the key row la fila de teclas, controls controles; picture imagen,
  stream transmitir / transmisión, quality calidad, resolution resolución, frame rate fotogramas por segundo (fps);
  window ventana, Desktop Escritorio, Apps, Menús, Teclado, Trackpad, puntero; Virtual Desktop Escritorio virtual,
  Virtual Display Pantalla virtual; Settings Ajustes, Permissions Permisos, Remote Access Acceso remoto, Direct
  Wireless Connection Conexión inalámbrica directa, Send Audio Enviar audio, Mute Silenciar, Share Clipboard Compartir
  portapapeles, Share Camera Compartir cámara, Share Microphone Compartir micrófono; at home en casa, away from home
  fuera de casa; tap tocar, click hacer clic, touch and hold mantener pulsado, drag arrastrar, swipe deslizar, pinch
  pellizcar; copy copiar, paste pegar, save guardar; lock bloquear; Full Screen Pantalla completa; update actualizar,
  nightly build compilación nocturna, release versión (publicada); record grabar, video vídeo; game controller mando;
  Low Baja, Efficient Eficiente, Balanced Equilibrada, High Alta, Extreme Extrema.
- English stays: Sill, Sill Camera, Sill Microphone, Sill Folder, Sill Recordings, the icons' names, cmd opt ctrl shift.
- Apple's words, from this Mac's macOS: Ajustes del Sistema, Privacidad y seguridad, Accesibilidad, Grabación de
  pantalla (y del audio del sistema), Red local, Ítems de inicio y extensiones, Extensiones de cámara, modo de bajo
  consumo, No molestar, Dictado, Bloqueo Mayúsculas, fuente de entrada, teclas de función, datos móviles, pantalla de
  inicio, pantalla de bloqueo, Imagen dentro de imagen, Volúmenes extraíbles, Mandos de videojuegos, llavero,
  Papelera, carpeta Aplicaciones, Compartir Pantalla, Desplazamiento natural, Pantallas, reposo.
- For a reviewer: Spain's words where the two differ (enlazar, mando, ratón, vídeo, móvil); "the Mac"
  where no name is known is tu Mac, which can follow de and a; Picture Smoothing is masculine (suavizado: Bajo, Medio,
  Alto), the qualities feminine; la Sill Folder is feminine (la carpeta).
- Need a photo: Escritorio and Ajustes under the bar's icons; Micro and Cambiar on the key row; Mantener para mostrar
  controles de ventana (the Settings row measured in three lines).


## Korean (ko)

No contributor wrote Korean: all the sentences are drafts, marked "needs review".

- Tone: Apple's Korean: requests end in -하십시오, statements in -합니다; a status or a reason inside another
  sentence ends in a noun form (연결됨, 읽을 수 없음).
- A name or number put into a sentence takes both forms of its particle, as Apple writes them: %@이(가), %@을(를),
  %@은(는), %@와(과), %@(으)로.
- Punctuation: ‘ ’ round the name of a switch or button; … attached; a unit touches its number (8MB, 120Hz) except fps.
- Mac / 이 Mac ("your" is left out); an iPhone or iPad named by kind: 이 %@; device 기기; pair 페어링, 페어링됨;
  code 코드; the bar 막대, the key row 키 줄, controls 제어기; picture 화면 (영상 for a camera's), stream 스트리밍 /
  스트림, quality 품질, resolution 해상도, frame rate 프레임률, refresh rate 주사율; window 윈도우, Desktop 데스크탑,
  Apps 앱, Menus 메뉴, 키보드, 트랙패드, 포인터; Virtual Desktop 가상 데스크탑, Virtual Display 가상 디스플레이;
  Settings 설정, Permissions 권한, Remote Access 원격 접근, Direct Wireless Connection 직접 무선 연결, Send Audio
  오디오 보내기, Mute 음소거, Share Clipboard 클립보드 공유, Share Camera 카메라 공유, Share Microphone 마이크 공유;
  at home 집, away from home 외부; tap 탭, click 클릭, touch and hold 길게 터치, drag 드래그, swipe 쓸어넘기기,
  pinch 핀치; copy 복사, paste 붙여넣기, save 저장; lock 잠금, unlock 잠금 해제; Full Screen 전체 화면, minimize
  최소화, thumbnail 축소판; update 업데이트, nightly build 나이틀리 빌드, release 릴리즈; record 녹화 (sound: 녹음),
  video 비디오; Low 낮음, Efficient 효율, Balanced 균형, High 높음, Extreme 최고, Ultra 울트라, Pro 프로, Medium 중간.
- English stays: Sill, Sill Camera, Sill Microphone, Sill Folder, Sill Recordings, the icons' names, cmd opt ctrl shift,
  and the spoken names of the modifier keys (Command, Option, Control, Shift), as Apple's Korean keyboards print them.
- Apple's words, from this Mac's macOS: 시스템 설정, 개인정보 보호 및 보안, 손쉬운 사용, 화면 기록, 화면 및 시스템
  오디오 녹음, 로컬 네트워크, 로그인 항목 및 확장 프로그램, 카메라 확장 프로그램, 저전력 모드, 방해금지 모드, 받아쓰기,
  입력 소스, 기능 키, 셀룰러 데이터, 홈 화면, 잠금 화면, 화면 속 화면, 제거 가능한 볼륨, 게임 컨트롤러, 키체인,
  휴지통, 응용 프로그램 폴더, 화면 공유, 자연스러운 스크롤, 잠자기, 재시동.
- For a reviewer: 암호 is both a Mac's password and a device's passcode, as in Apple's Korean; 키 is both a key of the
  keyboard and a cryptographic key; the tour's bold words are nouns and the pieces after them begin with a particle or
  하여 (드래그하여 포인터를 이동하고, 탭하여 포인터 위치를 클릭합니다); "A to Z" is 가나다순.
- Need a photo: 데스크탑 under the bar's icon, 마이크 and 전환 on the key row, 길게 눌러 윈도우 제어기 보기 (the
  Settings row measured in three lines).


## Brazilian Portuguese (pt-BR)

No contributor has written Brazilian Portuguese yet (rafabittt offered to in #632): all the sentences are drafts,
marked "needs review", for a native speaker to correct.

- Tone: você; requests in the imperative (Toque, Escolha, Ative); a result in the past (não foi possível…, foi salvo).
- Capitals as the English has them: a title or button in English title case has Apple's Brazilian title case
  (Atualizar Agora, Compartilhar Câmera); a sentence has sentence case.
- Punctuation: “ ” round the name of a switch or button where the sentence needs it; … attached; decimal comma; 1.000.
- Mac o Mac / este Mac / seu Mac; an iPhone or iPad named by kind: este %@ (neste, deste), o %@; device dispositivo;
  pair emparelhar, emparelhamento, emparelhado; code código; the bar a barra, the key row a fileira de teclas, controls
  controles; picture imagem, stream transmitir / transmissão, quality qualidade, resolution resolução, frame rate
  taxa de quadros (fps); window janela, Desktop Mesa, Apps, Menus, Teclado, Trackpad, pointer cursor; Virtual Desktop
  Mesa Virtual, Virtual Display Tela Virtual; Settings Ajustes, Permissions Permissões, Remote Access Acesso Remoto,
  Direct Wireless Connection Conexão Sem Fio Direta, Send Audio Enviar Áudio, Mute Silenciar, Share Clipboard
  Compartilhar Área de Transferência, Share Camera Compartilhar Câmera, Share Microphone Compartilhar Microfone; at home
  em casa, away from home fora de casa; tap tocar, click clicar, touch and hold manter pressionado, drag arrastar, swipe
  deslizar, pinch pinçar; copy copiar, paste colar, save salvar; lock bloquear (a modifier key: travar); Full Screen
  Tela Cheia; update atualizar, nightly build compilação noturna, release versão (publicada); record gravar, video
  vídeo; game controller controle; quit encerrar; Low Baixa, Efficient Eficiente, Balanced Equilibrada, High Alta,
  Extreme Extrema, Medium (smoothing) Média, Standard Padrão.
- English stays: Sill, Sill Camera, Sill Microphone, Sill Folder, Sill Recordings, the icons' names, cmd opt ctrl shift,
  and the spoken names of the keys (Command, Option, Control, Shift, Caps Lock), as Apple's Brazilian systems say them.
- Apple's words, from this Mac's macOS: Ajustes do Sistema, Privacidade e Segurança, Acessibilidade, Gravação de Tela,
  Gravação do Áudio do Sistema e da Tela, Rede Local, Itens de Início de Sessão e Extensões, Extensões de Câmera, Modo
  Pouca Energia, Não Perturbe, Ditado, Teclas de Função, Dados Celulares, Tela de Início, Tela Bloqueada, PIP, Volumes
  Removíveis, Controles de Videogame, Chaves (the keychain), Lixo, pasta Aplicativos, Compartilhamento de Tela,
  Rolagem natural, Telas, repouso, autenticação (notarization).
- For a reviewer: Mesa for the Desktop, as macOS in Brazil names it, where many people say "área de trabalho"; "this
  iPad" and "the Mac" put after a preposition are seu iPad and seu Mac (em seu iPad), since em este and de o would have to
  contract; a Mac's name stands
  after "em" and "de" without an article (em MacBook de Ana).
- Need a photo: Mesa and Ajustes fit the bar; Mic and Trocar on the key row; Manter Pressionado para Mostrar Controles da
  Janela (the Settings row measured in three lines); Seguinte and Pular in the tour.
