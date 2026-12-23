# Логический квинтет для iPhone: где что и что осталось

Репозиторий: https://github.com/aries-rst/logicquintet-ios (весь код там; в этой папке только план, тексты карточки и снимки).
Bundle ID `com.aries-rst.logicquintet.app`, App Store ID 6851065803, версия 1.0, iOS 16+, только iPhone, портрет.
Премиум: `com.ariesrst.logicquintet.app.premium`, $9.99, разовая покупка.

## Устройство
- `LogicQuintet/Core` — правила и решатели, результат совпадает с Android (98 984 строки сверки).
- `LogicQuintet/App` — экраны, звук, реклама, покупка, игра рядом (MultipeerConnectivity, только iPhone с iPhone).
- `LogicQuintet/Res` — тексты 17 языков, поля, картинки, музыка (m4a), звуки (wav).
- `store/` — тексты карточки (`card.json`) и снимки, `tools/asc_card.py` заполняет ими App Store Connect.

## GitHub Actions
- **iOS Build**: при изменении кода собирает игру в симуляторе и кладёт снимки экранов в ветку `shots`.
- **iOS Build → Run workflow**: подписанная сборка в TestFlight.
- **Store card → Run workflow**: заполняет карточку. На проверку ничего не отправляет.

## Перед отправкой на проверку (нажимает только владелец)
1. Проверить на iPhone: пять игр, звук, покупку (в TestFlight бесплатно), игру рядом на двух iPhone.
2. В App Store Connect заполнить «Конфиденциальность приложения»: реклама AdMob, как у шашек.
3. Приложить к версии покупку «Премиум» (первая покупка отправляется вместе с версией).
4. С апреля 2027 Apple требует iOS 27 SDK: если отправка будет позже, в `build.yml` заменить `macos-26` на `xcode-27`.
