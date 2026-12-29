# Versioning and release-note reference

[Documentation](../README.md) · [Release process](../RELEASES.md) · [Google Play publishing](../PLAY_STORE.md)

This document contains version-specific Play Console text and historical draft
announcement payloads. Play's **What's new** field permits **500 characters per
language**. Use only the blocks for the build being distributed, not this entire
document. Localized payloads below are preserved in their intended languages.

**Publication is not established by this file.** Historical dates were not
recorded here, and early announcement templates contain placeholders and claims
that must not be copied as current behavior. Confirm the shipped binary and
current [privacy/publication gate](../PLAY_STORE_UPDATE.md#7-mandatory-privacy-audience-and-release-gate).
The [1.1.0 candidate notes](#candidate-invadeio-110--faster-maps-audio-and-battles-smarter-ai-and-stability-fixes)
are not suitable for a listing-only refresh without that application build.

## Version fields

The [release guide](../RELEASES.md#before-merging-a-release) owns the required
version-increase checks. This table identifies the corresponding fields:

| Field | Location | Meaning | Rule |
|---|---|---|---|
| `config/version` | `project.godot` | Source/release version, also used by telemetry | `MAJOR.MINOR.PATCH` |
| `version/name` | Android and Android AAB export presets | Player-visible version | Matches the source version |
| `version/code` | Both Android presets | Internal Play version code | Increasing, never reused for the production package |
| `application/short_version` | Both iOS presets | Player-visible version | Matches the source version |
| `application/version` | iOS presets | Build number | CI supplies `GITHUB_RUN_NUMBER` to Xcode; App Store distribution needs increasing valid build numbers |

Convention: patch versions are fixes, minor versions introduce content/features,
and major versions mark substantial milestones. The two Android presets must
have matching names/codes; Play's maximum code is 2,100,000,000. Android and iOS
store numbering are independent. Check used Android codes in **App bundle
explorer**, never by guessing from source history.

Older save formats are validated/migrated by the game. A future-format save
blocks writes rather than being overwritten; this is separate from application
version numbering.

## Before each release

Follow [RELEASES.md](../RELEASES.md#before-merging-a-release), add accurate notes
and a history entry here in ascending version order, and confirm the artifact
and Console version. Do not treat a placeholder date or prepared text as a
record of publication.

## Historical draft: invade.io 0.1.0 — first public release

`versionCode` 1 · `versionName` 0.1.0. The original templates describe an internal
test → closed test → production sequence; actual publication dates are not
recorded here. These are archived payloads, not the current feature reference.

### Play Console notes (Spanish)

Historical localized payload; verify applicability before reuse.

```
Primera versión pública de invade.io.
• Campaña de 30 niveles: capitales, fábricas, selva, oasis, fortalezas y rutas marítimas.
• Conquista libre en expediciones y desafío diario con reglas rotatorias.
• Misiones diarias, racha que perdona un día de ausencia y 20 logros.
• Invasiones regionales de tres frentes sobre ciudades reales.
• Mejoras de ejército, rangos, atlas de ciudades reales y estética desbloqueable.
• Sin anuncios, sin compras y sin conexión. Guardado local con copia exportable.
15 idiomas, incluido español e inglés.
```

### What's new on Play (English)

Historical English payload; verify applicability before reuse.

```
First public release of invade.io.
• A 30-level campaign: capitals, factories, jungle, oases, fortresses and sea routes.
• Free-conquest expeditions and a daily challenge with rotating rules.
• Daily missions, a streak that forgives one missed day, and 20 achievements.
• Regional three-front invasions across real cities.
• Army upgrades, ranks, an atlas of real cities and unlockable looks.
• No ads, no purchases, plays offline. Local save with an exportable backup.
15 languages, including Spanish and English.
```

### Archived long-form announcement templates

These original Spanish/English templates have no Play field-length limit and
contain publication-date placeholders. They are retained for history, not as
verified current announcements. In particular, historical network/privacy and
accessibility wording must not override the current source or shipped behavior.

```
invade.io 0.1.0 — primera versión pública

Ya disponible en Google Play:
https://play.google.com/store/apps/details?id=macarronesc.invadeio
(FECHA DE PUBLICACIÓN)

Estrategia territorial en vertical y con una mano: eliges una base, arrastras el dedo y las tropas
marchan a conquistar la siguiente. El mapa es el mundo real, con costas, fronteras y más de mil
ciudades auténticas.

Qué incluye esta 0.1.0
• Campaña de 30 niveles repartida en seis continentes, cada uno con su regla: capitales que producen
  un 50 % más, fábricas neutrales, selva que frena las marchas un 20 %, oasis, fortalezas y rutas
  marítimas obligatorias. Cada quinto nivel espera un jefe con refuerzos propios.
• Conquista libre en expediciones de cinco regiones, con jefe y oro doble al cerrar cada una.
• Desafío diario con reglas rotatorias y las mismas fuerzas para todos los jugadores.
• Misiones diarias, recompensa con racha que perdona un día de ausencia y 20 logros.
• Invasiones regionales de tres frentes sobre ciudades reales.
• Mejoras de ejército (guarnición, reclutamiento, velocidad de marcha y botín), rangos, colecciones
  de ciudades reales y estética desbloqueable que no altera el combate.
• 15 idiomas, tema claro y oscuro, paleta para daltonismo, opción de reducir movimiento,
  velocidad de juego y respuesta táctil ajustable.

Lo que todavía no tiene
Ni anuncios, ni compras, ni cuentas, ni conexión. El progreso vive en el móvil y se puede exportar una
copia cuando se quiera. Requiere Android 7.0 o superior.

Primer número de la serie: 0.1.0 con versionCode 1. Las versiones siguientes suben el nombre y el
código tal como se explica en docs/store_listing/release_notes.md.
```

```
invade.io 0.1.0 — first public release

Available now on Google Play:
https://play.google.com/store/apps/details?id=macarronesc.invadeio
(PUBLISH DATE)

One-handed portrait territorial strategy: pick a base, drag your finger and your troops march out to
take the next one. The map is the real world, with coastlines, borders and more than a thousand real
cities.

What's in 0.1.0
• A 30-level campaign across six continents, each with its own rule: capitals that produce 50 % more,
  neutral factories, jungle that slows marches by 20 %, oases, fortresses and mandatory sea routes.
  Every fifth level waits a boss with its own reinforcements.
• Free conquest in five-region expeditions, each ending with a boss and double gold.
• A daily challenge with rotating rules and equal forces for every player.
• Daily missions, a streak reward that forgives one missed day, and 20 achievements.
• Regional three-front invasions across real cities.
• Army upgrades (garrison, recruitment, march speed and spoils), ranks, collections of real cities
  and unlockable looks that never change combat.
• 15 languages, light and dark themes, colour-blind palette, reduced-motion option, game speed
  and adjustable haptic feedback.

What it does not have yet
No ads, no purchases, no accounts, no connection. Progress lives on your phone and you can export a
copy whenever you want. Requires Android 7.0 or higher.

First release of the series: 0.1.0 with versionCode 1. Later versions bump the name and the code as
described in docs/store_listing/release_notes.md.
```

### Claims to avoid

Only advertise implemented behavior. Do not promise cloud saves, accounts,
online rankings, purchases, advertising, or multiplayer. Avoid keyword stuffing
and do not treat historical copy as a current privacy statement.

## Reference: invade.io 0.2.0 — invasions and languages

`versionCode` 3 · `versionName` 0.2.0.

Historical internal Console label: `0.2.0 (3) — Invasiones y 15 idiomas`.

Play Console payloads (under 500 characters per language):

```
<es-ES>
¡Nueva actualización de invade.io!
• 36 regiones de invasión y 108 frentes, con progreso, recompensas y logros.
• Juega en 15 idiomas, incluido el árabe con interfaz de derecha a izquierda.
• Mejoras de navegación, resumen de batalla, contraste del mapa y respuesta táctil.
• Estadísticas de uso e informes de fallos opcionales, desactivados de forma predeterminada.
• Tu progreso anterior se conserva al actualizar.
</es-ES>
<en-US>
A major update for invade.io!
• Explore 36 invasion regions and 108 fronts, with progression, rewards, and achievements.
• Play in 15 languages, including Arabic with a right-to-left interface.
• Improved navigation, battle briefings, map contrast, and haptic feedback.
• Usage analytics and crash reports are optional and off by default.
• Your existing progress is preserved when you update.
</en-US>
```

## Reference: invade.io 0.3.0 — accessibility and large screens

`versionCode` 4 · `versionName` 0.3.0.

Historical Play Console payloads (under 500 characters per language). The phrase
“screen-reader-friendly” describes the controls, not verified mobile TalkBack or
VoiceOver support; see [platform limitations](../PLATFORM_INTEGRATION.md#accessibility).

```
<es-ES>
¡Nueva actualización de invade.io!
• Más accesibilidad: texto grande, más contraste y controles de batalla para lector de pantalla.
• Menús y batallas para tabletas y apaisado, incluso al girar durante una partida.
• Partidas nuevas y guardados sin idioma siguen el idioma del dispositivo; se conserva tu elección.
• Más estabilidad en iPhone y diagnósticos opcionales.
• Tu progreso se conserva al actualizar.
</es-ES>
<en-US>
New invade.io update!
• Accessibility options: larger text, stronger map contrast, and screen-reader-friendly battle controls.
• Menus and battles adapt to tablets and landscape screens, including rotation during a match.
• New games and older saves without a saved language follow your device language; saved choices stay in place.
• Improved iPhone stability and optional diagnostics.
• Your progress is preserved when you update.
</en-US>
```

## Candidate: invade.io 0.3.1 — contributions and build safety

`versionCode` 5 · **owner must confirm code availability and publication status in Play Console**.

- Offline open-source licenses in Settings.
- Test installations separated from the production app and its saves.
- PR CI, secret/package checks, and isolated, approved production signing.

Publish the matching policy and review Data safety/consent requirements before
distributing. Proposed payloads below apply **only to a shipped 0.3.1 binary**,
not a listing refresh without a build. Each locale's text is under 500 characters;
confirm actual production behavior first:

```text
<es-ES>
• Consulta las licencias de código abierto desde Ajustes, también sin conexión.
• Se conserva tu progreso al actualizar.
</es-ES>
<en-US>
• Open-source licenses are available in Settings, including offline.
• Your existing progress is preserved when you update.
</en-US>
```

Listing assets and update procedure: [PLAY_STORE_UPDATE.md](../PLAY_STORE_UPDATE.md).

## Candidate: invade.io 0.3.2 — telemetry defaults and store refresh

`versionCode` 6 · **owner must confirm code availability and publication status in Play Console**.

- Usage statistics and crash reports start enabled for new or missing settings; saved choices, including opt-outs, remain unchanged.
- Each option can be disabled separately in Settings → Privacy; analytics events waiting to be sent are discarded when disabled.
- Telemetry uses the actual Godot Debug/Release build type; editor tooling, tests, and headless runs do not initialize providers.
- The Play listing and its localized phone/tablet gallery are refreshed across 15 languages. These are store materials, not new in-game features.

Publish the matching policy and review Data safety/consent requirements before
distributing. Proposed payloads below apply **only to a shipped 0.3.2 binary**;
confirm actual production behavior first:

```text
<es-ES>
• Las estadísticas de uso y los informes de fallos empiezan activados; se respetan tus preferencias guardadas. Desactiva cada opción en Ajustes → Privacidad.
• Tu progreso se conserva al actualizar.
</es-ES>
<en-US>
• Usage statistics and crash reports now start enabled; your saved choices are respected. Turn either off in Settings → Privacy.
• Your existing progress is preserved when you update.
</en-US>
<pt-BR>
• As estatísticas de uso e os relatórios de falhas agora começam ativados; suas preferências salvas são respeitadas. Desative cada opção em Configurações → Privacidade.
• Seu progresso é mantido ao atualizar.
</pt-BR>
<fr-FR>
• Les statistiques d’utilisation et les rapports d'erreur sont désormais activés au départ ; vos choix enregistrés sont respectés. Désactivez chaque option dans Paramètres → Confidentialité.
• Votre progression est conservée lors de la mise à jour.
</fr-FR>
<de-DE>
• Nutzungsstatistiken und Absturzberichte sind jetzt zunächst aktiviert; gespeicherte Einstellungen bleiben erhalten. Deaktiviere die Optionen einzeln unter Einstellungen → Privatsphäre.
• Dein Fortschritt bleibt beim Update erhalten.
</de-DE>
<it-IT>
• Le statistiche di utilizzo e i rapporti sugli incidenti sono ora attivi inizialmente; le preferenze salvate vengono rispettate. Disattiva ogni opzione in Impostazioni → Privacy.
• I tuoi progressi vengono conservati con l’aggiornamento.
</it-IT>
<ru-RU>
• Статистика использования и отчёты о сбоях теперь включены по умолчанию; сохранённые настройки учитываются. Каждую опцию можно отключить в разделе Настройки → Конфиденциальность.
• Ваш прогресс сохраняется при обновлении.
</ru-RU>
<tr-TR>
• Kullanım istatistikleri ve kilitlenme raporları artık başlangıçta açık; kaydedilmiş tercihleriniz korunur. Her seçeneği Ayarlar → Mahremiyet bölümünden kapatabilirsiniz.
• İlerlemeniz güncelleme sırasında korunur.
</tr-TR>
<ar>
• أصبحت إحصاءات الاستخدام وتقارير الأعطال مفعّلة افتراضيًا؛ تُحترم تفضيلاتك المحفوظة. يمكنك تعطيل كل خيار على حدة من إعدادات → خصوصية.
• يُحفظ تقدمك عند التحديث.
</ar>
<hi-IN>
• उपयोग के आँकड़े और दुर्घटना की रिपोर्ट अब शुरुआत में चालू रहते हैं; आपकी सहेजी गई पसंद का सम्मान किया जाता है। सेटिंग्स → गोपनीयता में हर विकल्प अलग से बंद करें।
• अपडेट करने पर आपकी प्रगति सुरक्षित रहती है।
</hi-IN>
<id>
• Statistik penggunaan dan laporan kerusakan kini aktif secara default; pilihan yang tersimpan tetap dihormati. Nonaktifkan setiap opsi di Pengaturan → Pribadi.
• Progres Anda tetap tersimpan saat memperbarui.
</id>
<vi>
• Thống kê sử dụng và báo cáo sự cố hiện được bật mặc định; lựa chọn đã lưu của bạn được giữ nguyên. Tắt từng tùy chọn trong Cài đặt → Sự riêng tư.
• Tiến trình của bạn được giữ lại khi cập nhật.
</vi>
<zh-CN>
• 使用统计和崩溃报告现在默认开启；已保存的选择保持不变。可在设置 → 隐私中分别关闭这两个选项。
• 更新后保留现有游戏进度。
</zh-CN>
<ja-JP>
• 利用状況の統計とクラッシュレポートが初期設定で有効になりました。保存済みの設定は引き継がれます。設定 → プライバシーでそれぞれ無効にできます。
• アップデート後もゲームの進行状況は保持されます。
</ja-JP>
<ko-KR>
• 사용 통계와 충돌 보고서가 이제 기본으로 켜집니다. 저장된 설정은 그대로 유지됩니다. 설정 → 개인정보에서 각 항목을 따로 끌 수 있습니다.
• 업데이트해도 기존 게임 진행 상황이 유지됩니다.
</ko-KR>
```

Listing assets and update procedure: [PLAY_STORE_UPDATE.md](../PLAY_STORE_UPDATE.md).

## Candidate: invade.io 0.4.0 — faster battles and smoother startup

`versionCode` 7 · **owner must confirm code availability and publication status in Play Console**.

- Faster, smoother battles and menus: batched drawing, reused map geometry, coalesced interface updates, and animations that pause after five seconds without input.
- A new launch animation that can be skipped with a tap and is skipped entirely by Reduced Motion.
- Smaller production mobile packages through the optimized engine, font width-axis trimming, and export-only artwork exclusions.
- Safer save timing: interface-driven changes are grouped, while pause, background, close, purchases, and rewards still save immediately.
- Existing saves and progress remain compatible. The game still has no accounts, ads, purchases, or online play.

Publish the matching policy and review Data safety/consent requirements before
distributing. Proposed payloads below apply **only to a shipped 0.4.0 binary**;
confirm actual production behavior first. Translations are drafts and need the
same native-speaker review as the listing copy:

```text
<es-ES>
• Batallas y menús más fluidos: dibujo por lotes, mapas reutilizados y animaciones que se pausan sin interacción.
• Nueva animación de inicio, omitible con un toque y desactivada con Movimiento reducido.
• Descargas móviles más ligeras gracias al motor y las fuentes optimizados.
• Guardado más seguro: los cambios de interfaz se agrupan; pausa, segundo plano, cierre, compras y recompensas se guardan al instante.
• Las partidas y el progreso existentes siguen siendo compatibles.
</es-ES>
<en-US>
• Faster, smoother battles and menus with batched drawing, reused map geometry, and animations that pause after five seconds without input.
• A new launch animation, skippable with a tap and skipped by Reduced Motion.
• Smaller mobile downloads through the optimized engine and fonts.
• Safer save timing: interface changes are grouped, while pause, background, close, purchases, and rewards still save immediately.
• Existing saves and progress remain compatible.
</en-US>
<pt-BR>
• Batalhas e menus mais fluidos: desenho em lotes, mapas reutilizados e animações que pausam após cinco segundos sem interação.
• Nova animação de abertura, ignorável com um toque e desativada com Movimento reduzido.
• Downloads móveis menores com o motor e as fontes otimizados.
• Gravação mais segura: alterações de interface são agrupadas; pausa, segundo plano, fecho, compras e recompensas continuam a guardar imediatamente.
• Os saves e o progresso existentes continuam compatíveis.
</pt-BR>
<fr-FR>
• Batailles et menus plus fluides : dessin par lots, cartes réutilisées et animations qui se suspendent sans interaction.
• Nouvelle animation de lancement, ignorable d’un toucher et désactivée avec Mouvement réduit.
• Téléchargements mobiles plus légers grâce au moteur et aux polices optimisés.
• Sauvegarde plus sûre : les réglages d’interface sont regroupés ; pause, arrière-plan, fermeture, achats et récompenses restent immédiats.
• Les sauvegardes et la progression restent compatibles.
</fr-FR>
<de-DE>
• Flüssigere Kämpfe und Menüs: gebündeltes Zeichnen, wiederverwendete Karten und pausierende Animationen.
• Neue Startanimation, per Tippen überspringbar und bei Reduzierter Bewegung deaktiviert.
• Kleinere mobile Downloads durch optimierte Engine und Schriftarten.
• Sichereres Speichern: Oberflächenänderungen werden gebündelt; Pause, Hintergrund, Schließen, Käufe und Belohnungen speichern weiterhin sofort.
• Bestehende Spielstände und Fortschritte bleiben kompatibel.
</de-DE>
<it-IT>
• Battaglie e menu più fluidi: disegno in batch, mappe riutilizzate e animazioni in pausa dopo cinque secondi senza interazione.
• Nuova animazione di avvio, saltabile con un tocco e disattivata con Movimento ridotto.
• Download mobili più leggeri grazie al motore e ai font ottimizzati.
• Salvataggio più sicuro: le modifiche all’interfaccia vengono raggruppate; pausa, background, chiusura, acquisti e ricompense restano immediati.
• I salvataggi e i progressi esistenti restano compatibili.
</it-IT>
<ru-RU>
• Более плавные бои и меню: пакетная отрисовка, повторное использование карт и пауза анимаций через пять секунд без ввода.
• Новая анимация запуска: пропускается касанием и отключается при уменьшенном движении.
• Меньший размер мобильной загрузки благодаря оптимизированным движку и шрифтам.
• Надёжнее сохранение: изменения интерфейса группируются; пауза, фон, закрытие, покупки и награды по-прежнему сохраняются сразу.
• Существующие сохранения и прогресс остаются совместимыми.
</ru-RU>
<tr-TR>
• Daha akıcı savaşlar ve menüler: toplu çizim, yeniden kullanılan haritalar ve beş saniye işlem yapılmayınca duraklayan animasyonlar.
• Yeni açılış animasyonu bir dokunuşla atlanabilir ve Azaltılmış Hareket'te kapalıdır.
• Optimize edilmiş motor ve yazı tipleriyle daha küçük mobil indirmeler.
• Daha güvenli kayıt: arayüz değişiklikleri gruplanır; duraklatma, arka plan, kapatma, satın almalar ve ödüller anında kaydedilmeye devam eder.
• Mevcut kayıtlar ve ilerleme uyumlu kalır.
</tr-TR>
<ar>
• معارك وقوائم أكثر سلاسة: رسم مجمّع وخرائط معاد استخدامها ورسوم متحركة تتوقف بعد خمس ثوانٍ دون تفاعل.
• رسوم بدء جديدة يمكن تخطيها بلمسة وتُعطّل مع تقليل الحركة.
• تنزيلات جوال أصغر بفضل المحرك والخطوط المحسّنة.
• حفظ أكثر أمانًا: تُجمّع تغييرات الواجهة، بينما يظل الحفظ فوريًا عند الإيقاف المؤقت والخلفية والإغلاق والمشتريات والمكافآت.
• تظل عمليات الحفظ والتقدم الحالية متوافقة.
</ar>
<hi-IN>
• अधिक सहज लड़ाइयाँ और मेन्यू: बैच में ड्रॉइंग, दोबारा उपयोग किए गए मैप और पाँच सेकंड बिना इनपुट के बाद रुकने वाले एनिमेशन।
• नया लॉन्च एनिमेशन, टैप से छोड़ा जा सकता है और कम गति में बंद रहता है।
• अनुकूलित इंजन और फ़ॉन्ट के साथ छोटे मोबाइल डाउनलोड।
• अधिक सुरक्षित सेव: इंटरफ़ेस बदलाव एक साथ सेव होते हैं; पॉज़, बैकग्राउंड, बंद करना, खरीद और इनाम तुरंत सेव रहते हैं।
• मौजूदा सेव और प्रगति संगत रहती है।
</hi-IN>
<id>
• Pertempuran dan menu lebih lancar: penggambaran batch, peta dipakai ulang, dan animasi berhenti setelah lima detik tanpa interaksi.
• Animasi peluncuran baru, dapat dilewati dengan ketukan dan dinonaktifkan saat Gerakan Dikurangi.
• Unduhan seluler lebih kecil berkat mesin dan font yang dioptimalkan.
• Penyimpanan lebih aman: perubahan antarmuka dikelompokkan; jeda, latar belakang, penutupan, pembelian, dan hadiah tetap disimpan segera.
• Simpanan dan progres yang ada tetap kompatibel.
</id>
<vi>
• Trận chiến và menu mượt hơn: vẽ theo lô, bản đồ dùng lại và hoạt ảnh tạm dừng sau năm giây không tương tác.
• Hoạt ảnh khởi động mới, có thể bỏ qua bằng chạm và tắt khi bật Giảm chuyển động.
• Bản tải xuống di động nhỏ hơn nhờ engine và phông chữ được tối ưu.
• Lưu an toàn hơn: thay đổi giao diện được gom lại; tạm dừng, nền, đóng, mua và phần thưởng vẫn lưu ngay.
• Bản lưu và tiến trình hiện có vẫn tương thích.
</vi>
<zh-CN>
• 更流畅的战斗和菜单：批量绘制、复用地图，并在五秒无操作后暂停动画。
• 新的启动动画，轻触即可跳过，减少动态效果时自动禁用。
• 通过优化引擎和字体，移动端下载更小。
• 更安全的保存：界面改动会合并写入；暂停、切到后台、关闭、购买和奖励仍会立即保存。
• 现有存档和进度保持兼容。
</zh-CN>
<ja-JP>
• バトルとメニューがより滑らかに：描画をまとめ、マップを再利用し、5秒間操作がないとアニメーションを停止します。
• 新しい起動アニメーションはタップでスキップでき、視差効果を減らす設定では無効になります。
• 最適化されたエンジンとフォントでモバイルのダウンロードが軽量化。
• 保存がより安全に：画面設定の変更はまとめて保存され、一時停止・バックグラウンド・終了・購入・報酬は引き続き即時保存されます。
• 既存のセーブと進行状況は互換性を保ちます。
</ja-JP>
<ko-KR>
• 더 부드러운 전투와 메뉴: 일괄 그리기, 재사용되는 지도, 5초간 입력이 없으면 멈추는 애니메이션.
• 새 시작 애니메이션은 탭으로 건너뛸 수 있으며 동작 줄이기에서 비활성화됩니다.
• 최적화된 엔진과 글꼴로 모바일 다운로드 크기 감소.
• 더 안전한 저장: 화면 변경은 묶어서 저장하고, 일시정지·백그라운드·종료·구매·보상은 계속 즉시 저장됩니다.
• 기존 저장과 진행 상황은 호환됩니다.
</ko-KR>
```

Listing assets and update procedure: [PLAY_STORE_UPDATE.md](../PLAY_STORE_UPDATE.md).

## Candidate: invade.io 0.5.0 — support the project and polish

`versionCode` 8 · **owner must confirm code availability and publication status in Play Console**.

- An optional heart button in the main menu and Settings opens the project's Ko-fi page. It is not required and unlocks nothing; the game still has no ads or purchases.
- Restoring a backup or resetting progress now refreshes the menu, coins and badges immediately instead of after a restart.
- Square and diamond base shapes stay visible on light backgrounds; the diamond's tips are longer.
- Large text: screens scroll and keep keyboard/controller focus. Invasion and daily-challenge reward payouts were corrected, and accessibility, audio and theme preferences survive a progress reset.
- More stable map rendering at cropped edges, and known engine/driver diagnostics are filtered from crash reports (fatal crashes are never filtered).
- The browser demo, trailer renderer and contributor docs are repository/website changes and are not part of the mobile app.
- Existing saves and progress remain compatible.

The Ko-fi link opens an external payment page. Google Play's Payments policy may
reject in-app links to payments outside Play Billing; if the review flags it,
remove only the header button and the Settings button (see
[PLAY_STORE.md](../PLAY_STORE.md)). Proposed payloads below apply **only to a
shipped 0.5.0 binary**; translations are drafts and need native-speaker review:

```text
<es-ES>
• Nuevo botón opcional (corazón) en el menú y en Ajustes para apoyar el proyecto en Ko-fi.
• Al restaurar o reiniciar el progreso, el menú se actualiza al instante.
• Las bases cuadradas y diamante se ven bien sobre fondos claros.
• Con texto grande, las pantallas se desplazan y conservan el foco; se corrigen recompensas de invasiones y retos diarios, y los ajustes se mantienen al reiniciar el progreso.
• Mapas más estables. Las partidas existentes siguen siendo compatibles.
</es-ES>
<en-US>
• New optional heart button in the menu and Settings to support the project on Ko-fi.
• Restoring or resetting progress now updates the menu instantly.
• Square and diamond bases stay visible on light backgrounds.
• With large text, screens scroll and keep focus; invasion and daily-challenge rewards were fixed, and preferences are kept after a progress reset.
• More stable maps. Existing saves remain compatible.
</en-US>
<pt-BR>
• Novo botão opcional (coração) no menu e em Ajustes para apoiar o projeto no Ko-fi.
• Ao restaurar ou reiniciar o progresso, o menu é atualizado na hora.
• Bases quadradas e em losango ficam visíveis em fundos claros.
• Com texto grande, as telas rolam e mantêm o foco; recompensas de invasões e desafios diários corrigidas, e as preferências permanecem após reiniciar o progresso.
• Mapas mais estáveis. Os saves existentes continuam compatíveis.
</pt-BR>
<fr-FR>
• Nouveau bouton facultatif (cœur) dans le menu et les Réglages pour soutenir le projet sur Ko-fi.
• Après une restauration ou une réinitialisation, le menu se met à jour immédiatement.
• Les bases carrées et en losange restent visibles sur fond clair.
• Avec un grand texte, les écrans défilent et gardent le focus ; récompenses des invasions et défis quotidiens corrigées, réglages conservés après réinitialisation.
• Cartes plus stables. Les sauvegardes existantes restent compatibles.
</fr-FR>
<de-DE>
• Neue optionale Herz-Schaltfläche in Menü und Einstellungen: unterstütze das Projekt auf Ko-fi.
• Nach Wiederherstellen oder Zurücksetzen aktualisiert sich das Menü sofort.
• Quadratische und rautenförmige Basen bleiben auf hellen Hintergründen sichtbar.
• Bei großer Schrift scrollen Bildschirme und behalten den Fokus; Belohnungen korrigiert, Einstellungen bleiben nach dem Zurücksetzen erhalten.
• Stabilere Karten. Bestehende Spielstände bleiben kompatibel.
</de-DE>
<it-IT>
• Nuovo pulsante facoltativo (cuore) nel menu e nelle Impostazioni per sostenere il progetto su Ko-fi.
• Dopo un ripristino o un azzeramento, il menu si aggiorna subito.
• Le basi quadrate e a rombo restano visibili sugli sfondi chiari.
• Con testo grande le schermate scorrono e mantengono il focus; corrette le ricompense di invasioni e sfide giornaliere, e le preferenze restano dopo l’azzeramento.
• Mappe più stabili. I salvataggi esistenti restano compatibili.
</it-IT>
<ru-RU>
• Новая необязательная кнопка-сердце в меню и настройках для поддержки проекта на Ko-fi.
• После восстановления или сброса прогресса меню обновляется сразу.
• Квадратные и ромбовидные базы видны на светлом фоне.
• При крупном тексте экраны прокручиваются и сохраняют фокус; исправлены награды за вторжения и ежедневные задания, а настройки сохраняются после сброса прогресса.
• Карты стали стабильнее. Существующие сохранения совместимы.
</ru-RU>
<tr-TR>
• Projeyi Ko-fi'de desteklemek için menüde ve Ayarlar'da yeni isteğe bağlı kalp düğmesi.
• İlerleme geri yüklendiğinde veya sıfırlandığında menü hemen güncellenir.
• Kare ve elmas tabanlar açık arka planlarda görünür kalır.
• Büyük yazıda ekranlar kaydırılır ve odağı korur; istila ve günlük görev ödülleri düzeltildi, tercihler ilerleme sıfırlandıktan sonra korunur.
• Daha kararlı haritalar. Mevcut kayıtlar uyumlu kalır.
</tr-TR>
<ar>
• زر قلب اختياري جديد في القائمة والإعدادات لدعم المشروع عبر Ko-fi.
• تتحدّث القائمة فورًا بعد استعادة التقدم أو إعادة ضبطه.
• تبقى القواعد المربعة والمعيّنة ظاهرة على الخلفيات الفاتحة.
• مع النص الكبير تصبح الشاشات قابلة للتمرير وتحافظ على التركيز؛ تم تصحيح مكافآت الغزوات والتحديات اليومية، وتبقى التفضيلات بعد إعادة ضبط التقدم.
• خرائط أكثر استقرارًا. تظل عمليات الحفظ الحالية متوافقة.
</ar>
<hi-IN>
• प्रोजेक्ट को Ko-fi पर सपोर्ट करने के लिए मेन्यू और सेटिंग्स में नया वैकल्पिक दिल बटन।
• प्रगति रीस्टोर या रीसेट करने पर मेन्यू तुरंत अपडेट होता है।
• चौकोर और डायमंड बेस हल्की पृष्ठभूमि पर भी दिखते हैं।
• बड़े टेक्स्ट में स्क्रीन स्क्रॉल होती हैं और फ़ोकस बना रहता है; आक्रमण और दैनिक चुनौती के इनाम ठीक किए गए, और प्रगति रीसेट के बाद पसंदें बनी रहती हैं।
• अधिक स्थिर मैप। मौजूदा सेव संगत रहते हैं।
</hi-IN>
<id>
• Tombol hati opsional baru di menu dan Pengaturan untuk mendukung proyek di Ko-fi.
• Setelah memulihkan atau mereset progres, menu langsung diperbarui.
• Basis persegi dan belah ketupat tetap terlihat di latar terang.
• Dengan teks besar, layar dapat digulir dan fokus terjaga; hadiah invasi dan tantangan harian diperbaiki, dan preferensi tetap ada setelah reset progres.
• Peta lebih stabil. Simpanan yang ada tetap kompatibel.
</id>
<vi>
• Nút trái tim tùy chọn mới trong menu và Cài đặt để ủng hộ dự án trên Ko-fi.
• Sau khi khôi phục hoặc đặt lại tiến trình, menu cập nhật ngay.
• Căn cứ vuông và kim cương vẫn rõ trên nền sáng.
• Với chữ lớn, màn hình cuộn được và giữ tiêu điểm; đã sửa phần thưởng xâm lược và thử thách hằng ngày, tùy chọn được giữ sau khi đặt lại tiến trình.
• Bản đồ ổn định hơn. Bản lưu hiện có vẫn tương thích.
</vi>
<zh-CN>
• 菜单和设置中新增可选的爱心按钮，可通过 Ko-fi 支持项目。
• 恢复或重置进度后，菜单会立即更新。
• 方形和菱形基地在浅色背景上依然清晰可见。
• 大字体下界面可滚动并保持焦点；修复了入侵和每日挑战的奖励，重置进度后偏好设置得以保留。
• 地图更稳定。现有存档保持兼容。
</zh-CN>
<ja-JP>
• メニューと設定に、Ko-fi でプロジェクトを支援できる任意のハートボタンを追加。
• 進行状況の復元やリセット後、メニューがすぐに更新されます。
• 四角形とひし形の拠点が明るい背景でも見えやすくなりました。
• 大きな文字でも画面がスクロールしフォーカスを保持。侵攻とデイリーチャレンジの報酬を修正し、進行状況のリセット後も設定を保持します。
• マップがより安定。既存のセーブとの互換性は維持されます。
</ja-JP>
<ko-KR>
• 메뉴와 설정에 Ko-fi로 프로젝트를 후원할 수 있는 선택형 하트 버튼이 추가되었습니다.
• 진행 상황을 복원하거나 초기화하면 메뉴가 즉시 갱신됩니다.
• 사각형과 마름모 기지가 밝은 배경에서도 잘 보입니다.
• 큰 글자에서도 화면이 스크롤되고 포커스가 유지됩니다. 침공과 일일 챌린지 보상을 수정했으며 진행 초기화 후에도 설정이 유지됩니다.
• 더 안정적인 지도. 기존 저장과 호환됩니다.
</ko-KR>
```

Listing assets and update procedure: [PLAY_STORE_UPDATE.md](../PLAY_STORE_UPDATE.md).

## Candidate: invade.io 1.0.0 — Ascension, secrets and 19 languages

`versionCode` 9 · **owner must confirm code availability and publication status in Play Console**.

- **Ascension:** once all 30 campaign levels are cleared, nine harder tiers replay the campaign maps with stronger garrisons, extra rival armies, tighter three-star times and bonus gold. Four new upgrades (Fortification, Barracks, Conscription, Siege engineers) and a second invasion season of 23 regions (69 fronts, 59 regions and 177 fronts in total) complete the late game. Existing content is unchanged.
- **Secret achievements:** six hidden achievements (28 in total) show only a cryptic hint until unlocked.
- **19 languages:** Polish, Ukrainian, Traditional Chinese and Thai join the existing 15. The new translations are drafts and need native-speaker review.
- **Settings and pause:** an icon-based Settings screen, a simpler pause menu with clearer "Leave battle" wording, and an optional Battle controls button next to Pause (Settings → Accessibility; off by default).
- **Fixes:** Android edge-to-edge display detection, privacy opt-outs kept when a backup's privacy copy is stale, one rule for daily-challenge completion and rewards, and safer reset and save handling.
- The browser demo, theme toggle, store tooling and dependency updates are repository/website changes and are not part of the mobile app.
- Existing saves and progress remain compatible (save format 8 loads format 7 unchanged).

Proposed payloads below apply **only to a shipped 1.0.0 binary**; translations are drafts and need native-speaker review:

```text
<es-ES>
• Ascensión: tras la campaña, rejuega los 30 mapas en 9 niveles más difíciles con oro extra y 4 mejoras nuevas; 23 regiones de invasión nuevas.
• 6 logros secretos (28 en total).
• 4 idiomas nuevos: polaco, ucraniano, chino tradicional y tailandés (19 en total).
• Ajustes con iconos, menú de pausa más simple y botón opcional de Controles de batalla.
• Mejoras en la pantalla de Android, la privacidad y las recompensas diarias. Tus partidas siguen siendo compatibles.
</es-ES>
<en-US>
• Ascension: after the campaign, replay all 30 maps in 9 harder tiers with bonus gold and 4 new upgrades; 23 new invasion regions.
• 6 secret achievements (28 in total).
• 4 new languages: Polish, Ukrainian, Traditional Chinese and Thai (19 in total).
• Icon-based Settings, a simpler pause menu and an optional Battle controls button.
• Fixes for Android display, privacy choices and daily rewards. Existing saves remain compatible.
</en-US>
<pt-BR>
• Ascensão: depois da campanha, jogue os 30 mapas de novo em 9 níveis mais difíceis, com ouro extra e 4 melhorias novas; 23 novas regiões de invasão.
• 6 conquistas secretas (28 no total).
• 4 novos idiomas: polonês, ucraniano, chinês tradicional e tailandês (19 no total).
• Ajustes com ícones, menu de pausa mais simples e botão opcional de Controles de batalha.
• Correções na tela do Android, na privacidade e nas recompensas diárias. Seus saves continuam compatíveis.
</pt-BR>
<fr-FR>
• Ascension : après la campagne, rejouez les 30 cartes en 9 paliers plus difficiles, avec de l’or en bonus et 4 améliorations ; 23 nouvelles régions d’invasion.
• 6 succès secrets (28 au total).
• 4 nouvelles langues : polonais, ukrainien, chinois traditionnel et thaï (19 au total).
• Réglages à icônes, menu pause simplifié et bouton facultatif Contrôles de combat.
• Corrections de l’affichage Android, de la confidentialité et des récompenses quotidiennes. Vos sauvegardes restent compatibles.
</fr-FR>
<de-DE>
• Aufstieg: Spiele nach der Kampagne alle 30 Karten in 9 schwereren Stufen erneut – mit Bonus-Gold und 4 neuen Upgrades; 23 neue Invasionsregionen.
• 6 geheime Erfolge (insgesamt 28).
• 4 neue Sprachen: Polnisch, Ukrainisch, Traditionelles Chinesisch und Thai (insgesamt 19).
• Einstellungen mit Symbolen, einfacheres Pausenmenü und optionale Schaltfläche für Kampfkontrollen.
• Korrekturen bei Android-Anzeige, Datenschutz und täglichen Belohnungen. Bestehende Spielstände bleiben kompatibel.
</de-DE>
<it-IT>
• Ascensione: dopo la campagna, rigioca tutte le 30 mappe in 9 livelli più difficili con oro extra e 4 nuovi potenziamenti; 23 nuove regioni di invasione.
• 6 obiettivi segreti (28 in totale).
• 4 nuove lingue: polacco, ucraino, cinese tradizionale e thailandese (19 in totale).
• Impostazioni con icone, menu di pausa più semplice e pulsante facoltativo Controlli di battaglia.
• Correzioni a schermo Android, privacy e ricompense giornaliere. I salvataggi esistenti restano compatibili.
</it-IT>
<ru-RU>
• Вознесение: после кампании проходите все 30 карт заново на 9 более сложных уровнях с бонусным золотом и 4 новыми улучшениями; 23 новых региона вторжений.
• 6 секретных достижений (всего 28).
• 4 новых языка: польский, украинский, традиционный китайский и тайский (всего 19).
• Настройки с иконками, более простое меню паузы и необязательная кнопка «Управление боем».
• Исправления отображения на Android, конфиденциальности и ежедневных наград. Существующие сохранения совместимы.
</ru-RU>
<tr-TR>
• Yükseliş: kampanyadan sonra 30 haritanın tamamını 9 daha zor kademede, ekstra altın ve 4 yeni geliştirmeyle yeniden oyna; 23 yeni istila bölgesi.
• 6 gizli başarım (toplam 28).
• 4 yeni dil: Lehçe, Ukraynaca, Geleneksel Çince ve Tayca (toplam 19).
• Simgeli Ayarlar, daha sade duraklatma menüsü ve isteğe bağlı Savaş kontrolleri düğmesi.
• Android ekranı, gizlilik ve günlük ödüllerde düzeltmeler. Mevcut kayıtlar uyumlu kalır.
</tr-TR>
<ar>
• الارتقاء: بعد الحملة أعد لعب الخرائط الثلاثين في 9 مستويات أصعب مع ذهب إضافي و4 ترقيات جديدة؛ و23 منطقة غزو جديدة.
• 6 إنجازات سرية (28 إنجازًا في المجموع).
• 4 لغات جديدة: البولندية والأوكرانية والصينية التقليدية والتايلاندية (19 لغة في المجموع).
• إعدادات بالأيقونات وقائمة إيقاف مؤقت أبسط وزر اختياري لضوابط المعركة.
• إصلاحات في عرض أندرويد والخصوصية والمكافآت اليومية. تظل عمليات الحفظ الحالية متوافقة.
</ar>
<hi-IN>
• आरोहण: अभियान के बाद सभी 30 मैप 9 कठिन स्तरों में दोबारा खेलें, अतिरिक्त सोना और 4 नए अपग्रेड के साथ; 23 नए आक्रमण क्षेत्र।
• 6 गुप्त उपलब्धियाँ (कुल 28)।
• 4 नई भाषाएँ: पोलिश, यूक्रेनी, पारंपरिक चीनी और थाई (कुल 19)।
• आइकनों वाली सेटिंग्स, सरल पॉज़ मेन्यू और वैकल्पिक युद्ध नियंत्रण बटन।
• Android डिस्प्ले, गोपनीयता और दैनिक इनामों में सुधार। मौजूदा सेव संगत रहते हैं।
</hi-IN>
<id>
• Asensi: setelah kampanye, mainkan ulang semua 30 peta di 9 tingkat yang lebih sulit dengan emas ekstra dan 4 peningkatan baru; 23 wilayah invasi baru.
• 6 pencapaian rahasia (total 28).
• 4 bahasa baru: Polandia, Ukraina, Mandarin Tradisional, dan Thai (total 19).
• Pengaturan berikon, menu jeda yang lebih sederhana, dan tombol opsional Kontrol pertempuran.
• Perbaikan tampilan Android, privasi, dan hadiah harian. Simpanan yang ada tetap kompatibel.
</id>
<vi>
• Thăng cấp: sau chiến dịch, chơi lại cả 30 bản đồ ở 9 cấp độ khó hơn với thêm vàng và 4 nâng cấp mới; 23 khu vực xâm lược mới.
• 6 thành tích bí mật (tổng 28).
• 4 ngôn ngữ mới: tiếng Ba Lan, Ukraina, Trung phồn thể và Thái (tổng 19).
• Cài đặt có biểu tượng, menu tạm dừng gọn hơn và nút Điều khiển trận chiến tùy chọn.
• Sửa lỗi hiển thị Android, quyền riêng tư và phần thưởng hằng ngày. Bản lưu hiện có vẫn tương thích.
</vi>
<zh-CN>
• 晋升：通关战役后，可在 9 个更难的层级中重玩全部 30 张地图，获得额外金币和 4 种新升级；新增 23 个入侵地区。
• 6 个隐藏成就（共 28 个）。
• 新增 4 种语言：波兰语、乌克兰语、繁体中文和泰语（共 19 种）。
• 带图标的设置页、更简洁的暂停菜单，以及可选的战斗控制按钮。
• 修复 Android 显示、隐私和每日奖励问题。现有存档保持兼容。
</zh-CN>
<ja-JP>
• アセンション：キャンペーン後、全30マップをより難しい9段階で再プレイでき、ボーナスゴールドと新アップグレード4種を追加。侵攻地域も23か所増えました。
• 隠し実績6個を追加（合計28個）。
• 新言語4つ：ポーランド語、ウクライナ語、繁体字中国語、タイ語（合計19言語）。
• アイコン付きの設定画面、よりシンプルなポーズメニュー、任意のバトルコントロールボタン。
• Android の表示、プライバシー、デイリー報酬を修正。既存のセーブとの互換性は維持されます。
</ja-JP>
<ko-KR>
• 승천: 캠페인을 마친 뒤 30개 지도를 더 어려운 9단계로 다시 플레이하세요. 보너스 골드와 새 업그레이드 4종, 새 침공 지역 23곳이 추가됩니다.
• 비밀 업적 6개 추가(총 28개).
• 새 언어 4개: 폴란드어, 우크라이나어, 번체 중국어, 태국어(총 19개).
• 아이콘 기반 설정 화면, 더 간단한 일시정지 메뉴, 선택형 전투 조작 버튼.
• Android 화면, 개인정보, 일일 보상 문제를 수정했습니다. 기존 저장과 호환됩니다.
</ko-KR>
<pl-PL>
• Awans: po kampanii zagraj ponownie na wszystkich 30 mapach w 9 trudniejszych poziomach – z dodatkowym złotem i 4 nowymi ulepszeniami; 23 nowe regiony inwazji.
• 6 tajnych osiągnięć (łącznie 28).
• 4 nowe języki: polski, ukraiński, chiński tradycyjny i tajski (łącznie 19).
• Ustawienia z ikonami, prostsze menu pauzy i opcjonalny przycisk Sterowanie bitwą.
• Poprawki wyświetlania na Androidzie, prywatności i dziennych nagród. Istniejące zapisy pozostają zgodne.
</pl-PL>
<uk>
• Сходження: після кампанії проходьте всі 30 мап заново на 9 складніших рівнях із додатковим золотом і 4 новими покращеннями; 23 нові регіони вторгнень.
• 6 секретних досягнень (усього 28).
• 4 нові мови: польська, українська, традиційна китайська та тайська (усього 19).
• Налаштування з іконками, простіше меню паузи та необов’язкова кнопка «Керування боєм».
• Виправлення відображення на Android, приватності та щоденних нагород. Наявні збереження сумісні.
</uk>
<zh-TW>
• 晉升：通關戰役後，可在 9 個更困難的層級中重玩全部 30 張地圖，獲得額外金幣與 4 種新升級；新增 23 個入侵地區。
• 6 個隱藏成就（共 28 個）。
• 新增 4 種語言：波蘭語、烏克蘭語、繁體中文與泰語（共 19 種）。
• 附圖示的設定頁、更簡潔的暫停選單，以及可選的戰鬥控制按鈕。
• 修正 Android 顯示、隱私與每日獎勵問題。現有存檔保持相容。
</zh-TW>
<th>
• เลื่อนขั้น: หลังจบแคมเปญ เล่นทั้ง 30 แผนที่ซ้ำใน 9 ระดับที่ยากขึ้น พร้อมทองโบนัสและอัปเกรดใหม่ 4 แบบ และภูมิภาคบุกรุกใหม่ 23 แห่ง
• ความสำเร็จลับ 6 รายการ (รวม 28)
• ภาษาใหม่ 4 ภาษา: โปแลนด์ ยูเครน จีนตัวเต็ม และไทย (รวม 19)
• การตั้งค่าแบบไอคอน เมนูหยุดชั่วคราวที่เรียบง่ายขึ้น และปุ่มการควบคุมการต่อสู้แบบเลือกได้
• แก้ไขการแสดงผล Android ความเป็นส่วนตัว และรางวัลรายวัน เซฟเดิมยังใช้งานได้
</th>
```

Listing assets and update procedure: [PLAY_STORE_UPDATE.md](../PLAY_STORE_UPDATE.md).

## Candidate: invade.io 1.1.0 — faster maps, audio and battles, smarter AI and stability fixes

`versionCode` 10 · **owner must confirm code availability and publication status in Play Console**.

- **Faster battles and rendering:** batched map strokes cut draw calls by 81%–96% across map views and improve frame times by 14%–28%; Voronoi map generation is ~25% faster, and `CombatResolver` hot-path optimizations cut battle-tick combat cost by ~40%–47% with zero per-tick allocations.
- **Faster procedural music:** a rotation oscillator, fused chord-pad loops and per-render note caching cut `MusicSynth` synthesis time substantially without changing existing audio caches.
- **Smarter enemy AI:** extracted `AIPersonality` and fixed six tactical bugs (farthest-source joint projection, Opportunist fortress hold, joint overkill skip, siege-defense reinforcement, 3-way rival-capture projection, and sea-lane rear-base forwarding).
- **Smoother Army upgrades:** upgrade cards now update in place on purchase without rebuilding UI nodes or losing scroll/focus.
- **Stability and bug fixes:** guarded freed lambda captures with `WeakRef` (Sentry `GODOT-8`), fixed double rival scaling in Ascension, hardened save storage (save-text cache, corruption quarantine, `.tmp` cleanup, bounded/allowlisted loading), fixed head-on troop collision edge cases, improved the iOS backup picker (`UIScene`, 2 MB import cap), hardened Aptabase flushing/retry handling, and guarded invalid IDs across modes and the city atlas.
- **Architecture and tooling:** extracted `AIPersonality`, `CombatResolver`, `BattleOverlayRenderer`, and `SaveStorage`; direct `geo.json` loading and O(1) achievement lookup; hardened CI/export/verification scripts; README gameplay GIF, direct `/play/game/` links, share-preview metadata, and dependency updates are repository/website changes and are not part of the mobile app.
- Existing saves and progress remain compatible (no save-format bump).

Proposed payloads below apply **only to a shipped 1.1.0 binary**; translations other than English/Spanish are drafts and need native-speaker review:

```text
<es-ES>
• Mapas y batallas más fluidos: dibujo por lotes (hasta un 96 % menos de llamadas), generación de mapas un 25 % más rápida y combate optimizado.
• Música procedural mucho más rápida al iniciar y cambiar de pista.
• IA enemiga más lista: mejor defensa ante asedios, refuerzos, fortalezas y rutas marítimas.
• Mejoras de ejército sin perder el desplazamiento.
• Correcciones en Ascensión, colisiones, guardado, selector de iOS y un error de foco (GODOT-8). Tus partidas siguen siendo compatibles.
</es-ES>
<en-US>
• Faster maps and battles: batched drawing (up to 96% fewer draw calls), ~25% faster map generation, and optimized combat.
• Much faster procedural music synthesis.
• Smarter enemy AI: better siege defense, fortress holds, reinforcement, and sea-lane forwarding.
• Army upgrades now update in place without losing scroll position.
• Fixes for Ascension scaling, collisions, save safety, iOS backup picker, and a freed-focus error (GODOT-8). Existing saves remain compatible.
</en-US>
<pt-BR>
• Mapas e batalhas mais fluidos: desenho em lotes (até 96% menos chamadas), geração de mapas ~25% mais rápida e combate otimizado.
• Síntese de música procedural muito mais rápida.
• IA inimiga mais inteligente: melhor defesa contra cercos, reforços, fortalezas e rotas marítimas.
• Melhorias de exército sem perder a posição de rolagem.
• Correções em Ascensão, colisões, salvamento, seletor do iOS e foco (GODOT-8). Seus saves continuam compatíveis.
</pt-BR>
<fr-FR>
• Cartes et batailles plus fluides : dessin par lots (jusqu'à 96 % d'appels en moins), génération ~25 % plus rapide et combat optimisé.
• Synthèse de musique procédurale nettement plus rapide.
• IA ennemie plus maline : meilleure défense face aux sièges, renforts, forteresses et routes maritimes.
• Améliorations d'armée mises à jour sans perdre le défilement.
• Corrections sur l'Ascension, les collisions, la sauvegarde, iOS et le focus (GODOT-8). Vos sauvegardes restent compatibles.
</fr-FR>
<de-DE>
• Schnellere Karten und Kämpfe: gebündeltes Zeichnen (bis zu 96 % weniger Draw-Calls), ~25 % schnellere Kartengenerierung und optimierter Kampf.
• Deutlich schnellere prozedurale Musiksynthese.
• Schlauere Gegner-KI: bessere Belagerungsverteidigung, Festungen, Verstärkung und Seewege.
• Armee-Upgrades aktualisieren sich ohne Scroll-Verlust.
• Korrekturen bei Aufstieg, Kollisionen, Speicherung, iOS-Backup und Fokus (GODOT-8). Spielstände bleiben kompatibel.
</de-DE>
<it-IT>
• Mappe e battaglie più fluide: disegno in batch (fino al 96% di chiamate in meno), generazione ~25% più veloce e combattimento ottimizzato.
• Sintesi musicale procedurale molto più rapida.
• IA nemica più intelligente: migliore difesa dagli assedi, rinforzi, fortezze e rotte marittime.
• Potenziamenti dell'esercito aggiornati senza perdere lo scorrimento.
• Correzioni su Ascensione, collisioni, salvataggi, backup iOS e focus (GODOT-8). I salvataggi restano compatibili.
</it-IT>
<ru-RU>
• Карты и бои быстрее: пакетная отрисовка (до 96% меньше вызовов), генерация карт быстрее на ~25% и оптимизированный бой.
• Значительно ускорен синтез процедурной музыки.
• Умнее ИИ: лучше защита от осады, удержание крепостей, подкрепления и морские маршруты.
• Улучшения армии обновляются на месте без сброса прокрутки.
• Исправления Вознесения, столкновений, сохранений, выбора файлов iOS и фокуса (GODOT-8). Сохранения совместимы.
</ru-RU>
<tr-TR>
• Daha hızlı haritalar ve savaşlar: toplu çizim (%96'ya kadar daha az çizim çağrısı), ~%25 daha hızlı harita üretimi ve optimize edilmiş savaş.
• Çok daha hızlı prosedürel müzik sentezi.
• Daha akıllı düşman yapay zekası: daha iyi kuşatma savunması, kale tutma, takviye ve deniz yolları.
• Ordu geliştirmeleri kaydırma konumunu kaybetmeden güncellenir.
• Yükseliş, çarpışma, kayıt güvenliği, iOS yedek seçici ve odak (GODOT-8) düzeltmeleri. Kayıtlar uyumlu kalır.
</tr-TR>
<ar>
• خرائط ومعارك أسرع: رسم مجمّع (انخفاض استدعاءات الرسم حتى 96%) وتوليد خرائط أسرع بنحو 25% وقتال محسّن.
• تسريع كبير في توليد الموسيقى الإجرائية.
• ذكاء اصطناعي أذكى: دفاع أفضل ضد الحصار وحماية الحصون والتعزيزات والمسارات البحرية.
• تحديث ترقيات الجيش دون فقدان موضع التمرير.
• إصلاحات في الارتقاء والتصادمات والحفظ ومنتقي النسخ في iOS وخطأ التركيز (GODOT-8). تظل عمليات الحفظ متوافقة.
</ar>
<hi-IN>
• तेज़ मैप और लड़ाइयाँ: बैच ड्रॉइंग (96% तक कम ड्रॉ कॉल), ~25% तेज़ मैप जनरेशन और अनुकूलित युद्ध।
• प्रोसीजरल संगीत सिंथेसिस अब कहीं तेज़।
• स्मार्ट दुश्मन AI: बेहतर घेराबंदी रक्षा, किला रोक, सुदृढ़ीकरण और समुद्री मार्ग।
• आर्मी अपग्रेड अब स्क्रॉल स्थिति खोए बिना अपडेट होते हैं।
• आरोहण, टकराव, सेव सुरक्षा, iOS बैकअप पिकर और फ़ोकस त्रुटि (GODOT-8) के सुधार। मौजूदा सेव संगत रहते हैं।
</hi-IN>
<id>
• Peta dan pertempuran lebih cepat: gambar batch (hingga 96% lebih sedikit draw call), pembuatan peta ~25% lebih cepat, dan tempur lebih optimal.
• Sintesis musik prosedural jauh lebih cepat.
• AI musuh lebih cerdas: pertahanan pengepungan, menahan benteng, bala bantuan, dan jalur laut lebih baik.
• Peningkatan pasukan diperbarui tanpa kehilangan posisi gulir.
• Perbaikan Asensi, tabrakan, keamanan simpanan, pemilih cadangan iOS, dan fokus (GODOT-8). Simpanan tetap kompatibel.
</id>
<vi>
• Bản đồ và trận chiến nhanh hơn: vẽ theo lô (giảm tới 96% lệnh vẽ), tạo bản đồ nhanh hơn ~25% và tối ưu giao tranh.
• Tổng hợp nhạc theo thủ tục nhanh hơn nhiều.
• AI địch thông minh hơn: phòng thủ bao vây, giữ pháo đài, tiếp viện và tuyến biển tốt hơn.
• Nâng cấp quân đội cập nhật tại chỗ không mất vị trí cuộn.
• Sửa lỗi Thăng cấp, va chạm, an toàn lưu, chọn bản sao lưu iOS và tiêu điểm (GODOT-8). Bản lưu vẫn tương thích.
</vi>
<zh-CN>
• 地图与战斗更快：批量绘制（绘制调用减少多达 96%），地图生成提速约 25%，战斗计算更高效。
• 程序化音乐合成大幅提速。
• 敌方 AI 更聪明：改善围城防御、堡垒防守、援军支援与航线调兵。
• 军队升级卡片就地更新，不再丢失滚动位置。
• 修复晋升缩放、部队碰撞、存档安全、iOS 备份选择器及焦点释放报错（GODOT-8）。现有存档保持兼容。
</zh-CN>
<ja-JP>
• マップと戦闘が高速化：描画バッチ化（ドローコール最大96%削減）、マップ生成約25%高速化、戦闘処理を最適化。
• プロシージャル音楽の合成を大幅に高速化。
• 敵AIが賢く：包囲防衛、要塞維持、援軍、航路運用を改善。
• 軍のアップグレードがスクロール位置を保ったまま更新。
• アセンション、衝突、セーブ保護、iOSバックアップ選択、フォーカス解放エラー（GODOT-8）を修正。既存セーブ互換。
</ja-JP>
<ko-KR>
• 지도와 전투 속도 향상: 일괄 그리기(드로우 콜 최대 96% 감소), 지도 생성 약 25% 단축, 전투 연산 최적화.
• 절차적 음악 합성 속도 대폭 개선.
• 더 똑똑해진 적 AI: 포위 방어, 요새 유지, 지원군, 해로 이동 개선.
• 군대 업그레이드가 스크롤 위치를 유지하며 즉시 갱신됩니다.
• 승천 배율, 충돌, 저장 안정성, iOS 백업 선택기, 포커스 오류(GODOT-8) 수정. 기존 저장과 호환됩니다.
</ko-KR>
<pl-PL>
• Szybsze mapy i bitwy: rysowanie wsadowe (do 96% mniej wywołań), ~25% szybsze generowanie map i zoptymalizowana walka.
• Znacznie szybsza synteza muzyki proceduralnej.
• Sprytniejsze AI wroga: lepsza obrona przed oblężeniem, utrzymanie twierdz, posiłki i szlaki morskie.
• Ulepszenia armii aktualizują się bez utraty pozycji przewijania.
• Poprawki Awansu, kolizji, zapisów, wyboru kopii na iOS i fokusu (GODOT-8). Zapisy pozostają zgodne.
</pl-PL>
<uk>
• Швидші мапи й бої: пакетне малювання (до 96% менше викликів), генерація мап на ~25% швидша й оптимізований бій.
• Значно прискорено синтез процедурної музики.
• Розумніший ШІ ворога: краща оборона від облоги, утримання фортець, підкріплення й морські маршрути.
• Покращення армії оновлюються без втрати прокручування.
• Виправлення Сходження, зіткнень, збережень, вибору файлів iOS і фокуса (GODOT-8). Збереження сумісні.
</uk>
<zh-TW>
• 地圖與戰鬥更快：批次繪製（繪製呼叫減少高達 96%），地圖產生提速約 25%，戰鬥運算更高效。
• 程序化音樂合成大幅提速。
• 敵方 AI 更聰明：改善圍城防禦、堡壘防守、援軍支援與航線調兵。
• 軍隊升級卡片就地更新，不再遺失捲動位置。
• 修正晉升縮放、部隊碰撞、存檔安全、iOS 備份選擇器與焦點釋放錯誤（GODOT-8）。現有存檔保持相容。
</zh-TW>
<th>
• แผนที่และการต่อสู้เร็วขึ้น: วาดแบบกลุ่ม (ลดคำสั่งวาดได้ถึง 96%) สร้างแผนที่เร็วขึ้น ~25% และปรับปรุงการคำนวณการรบ
• สังเคราะห์เพลงประกอบเร็วขึ้นมาก
• AI ศัตรูฉลาดขึ้น: ป้องกันการปิดล้อม รักษาป้อม เสริมกำลัง และใช้เส้นทางทะเลดีขึ้น
• อัปเกรดกองทัพอัปเดตทันทีโดยไม่หลุดตำแหน่งเลื่อน
• แก้ไขการเลื่อนขั้น การชนกัน การบันทึก ตัวเลือกไฟล์สำรอง iOS และข้อผิดพลาดโฟกัส (GODOT-8) เซฟเดิมยังใช้งานได้
</th>
```

Listing assets and update procedure: [PLAY_STORE_UPDATE.md](../PLAY_STORE_UPDATE.md).

## Version reference

Dates were not recorded in this document. Confirm distributed versions in Play
Console and exact commits in GitHub releases; these rows are not deployment logs.

| Version | versionCode | Publication date | Scope described by the reference notes |
|---|---|---|---|
| 0.1.0 | 1 | Not recorded | Initial campaign, free conquest, daily challenge/missions, achievements, atlas, and cosmetics draft |
| 0.2.0 | 3 | Not recorded | 36 invasion regions / 108 fronts, 15 languages, optional telemetry, and UI improvements |
| 0.3.0 | 4 | Not recorded | Alternate controls, large-screen layouts, iOS improvements, and device-locale selection |
| 0.3.1 | 5 | Verify before distribution | License viewer and build isolation/hardening |
| 0.3.2 | 6 | Verify before distribution | Enabled telemetry defaults and localized store refresh |
| 0.4.0 | 7 | Verify before distribution | Faster battles/menus, launch animation, safer save timing, and smaller mobile builds |
| 0.5.0 | 8 | Verify before distribution | Optional Ko-fi support button, instant menu refresh after restore/reset, light-background base shapes, large-text and reward fixes, and more stable maps |
| 1.0.0 | 9 | Verify before distribution | Ascension tiers with four new upgrades and 23 more invasion regions, six secret achievements, four new languages (19), icon-based Settings, simpler pause menu with an optional Battle controls button, and privacy/daily-reward/Android fixes |
| 1.1.0 | 10 | Verify before distribution | Batched map rendering, faster Voronoi map generation, faster CombatResolver and MusicSynth, six tactical AI fixes, in-place Army upgrades, architecture extraction, and stability/save/iOS/telemetry fixes (GODOT-8) |
