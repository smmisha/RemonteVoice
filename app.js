(() => {
  'use strict';

  const STORAGE_KEY = 'remontevoice_site_lang';
  const SUPPORTED_LANGS = ['ru', 'uk', 'en'];

  const DEFAULT_RELEASES = {
    releaseTag: 'v0.1.52',
    releaseUrl: 'https://github.com/smmisha/RemonteVoice/releases/tag/v0.1.52',
    windows: {
      version: '0.1.52',
      msStoreUrl: '',
      setupUrl: 'https://github.com/smmisha/RemonteVoice/releases/download/v0.1.52/RemonteVoice-Setup-0.1.52.exe',
      setupFile: 'RemonteVoice-Setup-0.1.52.exe',
      setupBytes: 72233280,
      setupSha256: '7b016a2789af0f61270a77d3ff8020942f5c51d5a8405a3616e27c7cb6314c5a',
      msixUrl: 'https://github.com/smmisha/RemonteVoice/releases/download/v0.1.52/RemonteVoice-0.1.52.0-x64.msix',
      msixFile: 'RemonteVoice-0.1.52.0-x64.msix',
      msixBytes: 50276466,
      msixSha256: 'fbaf5c182f7fca10b8a9d85f3e5c8fef7cbc877d81d80ccc8b43741696ea4886'
    },
    android: {
      version: '0.1.43',
      packageId: 'dev.remontevoice.android',
      apkUrl: 'https://github.com/smmisha/RemonteVoice/releases/download/v0.1.52/RemonteVoice-Android-0.1.43-release.apk',
      apkFile: 'RemonteVoice-Android-0.1.43-release.apk',
      apkBytes: 2178414,
      apkSha256: '1bea35881c08a52510e0ab120e9567cb38768df6db31cb6abc126bfdf9658346',
      certSha256: '24e7a3bf3ceda0f066213ea97a84d840e717641fedc7cf40683255a2a41f22ed'
    },
    ios: {
      status: 'ready',
      version: '0.1.51',
      minOs: '17.0',
      ipaUrl: 'https://github.com/smmisha/RemonteVoice/releases/download/v0.1.52/RemonteVoice-iPhone-unsigned.ipa',
      ipaFile: 'RemonteVoice-iPhone-unsigned.ipa',
      ipaBytes: 704184,
      ipaSha256: '9dc0e1b6c889493ba38cfcf78072a667da3bc98b8c7bd8e19bd08dcbf64ed4d0'
    }
  };

  const I18N = {
    ru: {
      metaTitleHome: 'RemonteVoice — телефон как микрофон, наушники и экран для ПК по Wi-Fi',
      metaDescHome: 'Подключите смартфон к Windows 10/11 в локальной сети: виртуальный микрофон для звонков, возврат звука ПК в наушники телефона и просмотр экрана без облака.',
      metaTitlePrivacy: 'Политика конфиденциальности — RemonteVoice',
      metaDescPrivacy: 'Как RemonteVoice обрабатывает звук, экран и подключения: только локальная сеть, без облачных серверов, аккаунтов и аналитики.',
      navDownloads: 'Скачать',
      navHowItWorks: 'Как работает',
      navSetup: 'Быстрый старт',
      navPrivacy: 'Приватность',
      heroTitle: 'Телефон как микрофон, наушники и экран для ПК',
      heroLead: 'Передавайте голос со смартфона в Discord, Zoom или игры как отдельный микрофон Windows, слушайте звук компьютера в наушниках и при необходимости откройте экран ПК — напрямую по локальному Wi-Fi.',
      heroCtaDownload: 'Скачать для Windows, Android и iPhone',
      heroCtaHow: 'Как устроена связь',
      heroReqWin: 'Windows 10 / 11 x64',
      heroReqAndroid: 'Android 8.0+',
      heroReqIos: 'iPhone (iOS 17+)',
      stageStatus: 'TLS · Порт 8765 · Локальная сеть',
      stageHostLabel: 'Рабочий хост: DESKTOP-B8GGLVT',
      stageSubHost: 'Сверка сертификата из QR · без облака и учётных записей',
      tabMic: 'Голос → ПК',
      tabAudio: 'Звук ПК → Наушники',
      tabScreen: 'Экран ПК',
      routes: {
        mic: {
          from: 'Микрофон телефона',
          to: 'Виртуальный микрофон Windows',
          spark: false,
          desc: '48 кГц PCM по TLS-каналу поступает в системный виртуальный вход. Включается и выключается вручную одной кнопкой; встроенный микрофон ноутбука можно автоматически глушить на время сеанса.'
        },
        audio: {
          from: 'Звук Windows (WASAPI)',
          to: 'Наушники телефона',
          spark: false,
          desc: 'Звук приложений перехватывается в локальной сети без лишних эхопетель. При разрыве или закрытии хоста отдельный защитный процесс возвращает исходные устройства вывода Windows.'
        },
        screen: {
          from: 'Основной экран ПК',
          to: 'Окно просмотра (до 1920×1200)',
          spark: true,
          desc: 'Запускается только при включённом разрешении в Windows Host. Поток H.264 или JPEG не записывается на диск и автоматически останавливается при сворачивании клиента.'
        }
      },
      downloadsTitle: 'Скачать RemonteVoice',
      downloadsLead: 'Для работы нужны два компонента в одной локальной сети: приложение Host на Windows и клиент на телефоне.',
      winTitle: 'Windows 10 / 11 (x64)',
      winSub: 'Хост, виртуальный аудиодрайвер и QR-сопряжение',
      winBadge: 'Релиз v0.1.52',
      winBody: 'Управляет TLS-сервером, виртуальной аудиопарой, возвратом звука и защитой от сбоев при отключении.',
      winFeat1: 'Виртуальный микрофон и возврат WASAPI без сторонних микшеров',
      winFeat2: 'Изоляция динамиков ноутбука и восстановление ролей при разрыве',
      winFeat3: 'Трансляция основного экрана при явном согласии на хосте',
      winStorePending: 'Microsoft Store — скоро',
      winStoreReady: 'Скачать в Microsoft Store',
      winSetupBtn: 'Скачать установщик (.exe)',
      winStoreHint: 'Единый установщик: сам ставит RemonteVoice, правило брандмауэра и подписанный аудиодрайвер (Voicemeeter Banana). Публикация в Microsoft Store на проверке.',
      androidTitle: 'Android',
      androidSub: 'Клиент для звонков, наушников и экрана ПК',
      androidBadge: 'APK v0.1.43',
      androidBody: 'Подключается по QR-коду или сохранённому адресу хоста, работает в фоновом режиме сопряжения и поддерживает полноэкранный зум.',
      androidFeat1: 'Быстрое сопряжение через встроенный QR-сканер или ссылку remontevoice://',
      androidFeat2: 'Явное включение микрофона, управление громкостью и фоновое уведомление',
      androidFeat3: 'Отображение имени подключённого ПК и выбор из нескольких хостов',
      androidBtn: 'Скачать Android APK',
      androidCertPrefix: 'Сертификат подписи SHA-256:',
      iosTitle: 'iPhone',
      iosSub: 'Нативный клиент для iOS 17 и новее',
      iosBadge: 'IPA v0.1.51',
      iosBody: 'Нативный клиент для iPhone с QR-сканером, фоновым режимом ожидания и просмотром экрана ПК.',
      iosFeat1: 'Подключение по QR и локальной сети без промежуточных серверов',
      iosFeat2: 'Передача голоса 48 kHz и фоновый аудиосеанс в наушниках',
      iosFeat3: 'Неподписанный IPA для установки через AltServer, Sideloadly или iReSign',
      iosBtn: 'Скачать iOS IPA',
      iosSideloadLine: 'Неподписанный IPA — устанавливается через AltServer, Sideloadly или iReSign.',
      sizeUnitMb: 'МБ',
      copyHashLabel: 'Копировать SHA-256',
      copiedLabel: 'Скопировано',
      archTitle: 'Почему это работает стабильно',
      archLead: 'Каждое направление звука и экран вынесены в контролируемые потоки без облачного посредника.',
      arch1Title: 'Защита устройств Windows при сбоях',
      arch1Body: 'Перед началом сеанса Host запоминает исходные устройства вывода, микрофон и состояние mute. При обрыве Wi-Fi, закрытии телефона или аварийном завершении отдельный защитный механизм возвращает звук на ноутбук.',
      arch2Title: 'Нет лишней задержки и эхопетли',
      arch2Body: 'Голос телефона и системный звук Windows разведены по независимым каналам. Переполнение очереди микрофона не копит старую речь — звонок остаётся синхронным.',
      arch3Title: 'Прямая связь с отпечатком сертификата',
      arch3Body: 'При сканировании QR-кода смартфон фиксирует SHA-256 отпечаток TLS-сертификата хоста. Соединение принимается только на выбранном приватном IPv4-адаптере.',
      arch4Title: 'Работает в одном Wi-Fi и через мобильный хотспот',
      arch4Body: 'Если роутер изолирует клиентов, включите встроенный мобильный хотспот Windows 10/11 и выберите адаптер 192.168.137.1 прямо в списке адресов Host.',
      setupTitle: 'Три шага до первого звонка',
      setupLead: 'Настройка занимает пару минут и не требует регистрации аккаунта.',
      step1Tag: 'Шаг 1 · ПК',
      step1Title: 'Установите Windows Host',
      step1Body: 'Запустите RemonteVoice-Setup-0.1.52.exe — установщик автоматически поставит приложение, настроит брандмауэр и виртуальный аудиодрайвер (после первой установки драйвера перезагрузите ПК).',
      step2Tag: 'Шаг 2 · Смартфон',
      step2Title: 'Отсканируйте QR-код',
      step2Body: 'Нажмите «Новое сопряжение» в окне Host, откройте RemonteVoice на Android или iPhone и наведите камеру на QR-код или вставьте ссылку remontevoice://pair.',
      step3Tag: 'Шаг 3 · Звонок',
      step3Title: 'Выберите микрофон в программе',
      step3Body: 'Подключите наушники к телефону. В Discord, Zoom или браузере выберите устройство записи RemonteVoice Audio и включайте микрофон на смартфоне, когда нужно говорить.',
      faqTitle: 'Частые вопросы',
      faq1Q: 'Почему Windows SmartScreen просит подтверждение при запуске .exe установщика?',
      faq1A: 'Установщик собран из открытого репозитория и пока распространяется без коммерческого EV-сертификата кода. Внутри встроен официально подписанный аудиодрайвер Voicemeeter Banana (работает с Secure Boot), а приложение настраивает локальное правило брандмауэра на порту TCP <code>8765</code>. Полный SHA-256 опубликован прямо на странице для проверки файла.',
      faq2Q: 'Когда появится ссылка в Microsoft Store и как установить версию для iPhone?',
      faq2A: 'Windows Host уже отправлен на проверку в Microsoft Store — после публикации кнопка на этой странице сразу обновится на прямую ссылку Store. Для iPhone уже доступен неподписанный <code>RemonteVoice-iPhone-unsigned.ipa</code>, который можно установить через AltServer, Sideloadly или iReSign.',
      faq3Q: 'Как обновить Android APK и зачем указан SHA-256 сертификата?',
      faq3A: 'Публичный APK подписан постоянным релизным ключом (пакет <code>dev.remontevoice.android</code>, отпечаток сертификата <code>24e7a3bf...41f22ed</code>). Повторное совпадение этого отпечатка гарантирует, что последующие версии безопасно установятся поверх без потери сохранённых хостов.',
      faq4Q: 'Нужен ли интернет для работы RemonteVoice?',
      faq4A: 'Нет. После установки программы на ПК и телефон весь аудиопоток, управление и просмотр экрана идут строго внутри вашей локальной сети Wi-Fi или мобильного хотспота ноутбука.',
      footerCopy: 'Открытый проект под лицензией MIT. Работает в локальной сети.',
      footerReleases: 'Все релизы GitHub',
      footerRepo: 'Исходный код',
      footerPrivacy: 'Политика конфиденциальности',
      backHome: '← На главную',
      privacyTitle: 'Политика конфиденциальности RemonteVoice',
      privacyUpdated: 'Актуально на 5 декабря 2026 г. · Версия продукта: Windows Host 0.1.52 / Android 0.1.43 / iOS 0.1.51',
      privacy1Title: '1. Общие принципы',
      privacy1Body: 'RemonteVoice — клиент-серверное приложение для передачи звука и изображения в локальной сети между компьютером с Windows и вашим смартфоном. Проект не собирает телеметрию, рекламные идентификаторы или поведенческую аналитику и не требует создания учётной записи.',
      privacy2Title: '2. Какие данные обрабатываются локально',
      privacy2List: [
        'Аудиопоток микрофона телефона и системный звук Windows (PCM 48 кГц) передаются исключительно напрямую между вашими устройствами по шифрованному соединению TLS в локальной сети и не сохраняются на диск.',
        'Экран компьютера передаётся только при явном включении соответствующего переключателя в Windows Host и автоматическом завершении при закрытии экрана или потере связи; кадры не записываются в постоянное хранилище.',
        'Локальные параметры сопряжения (имя устройства, IP-адрес хоста, токены доступа и SHA-256 отпечаток сертификата Host) хранятся только на ваших устройствах (%APPDATA%\\RemonteVoice на Windows и защищённое хранилище Android/iOS).'
      ],
      privacy3Title: '3. Разрешения устройств',
      privacy3List: [
        'Микрофон (Android / iOS): используется для захвата вашего голоса и передачи на виртуальный микрофон Windows только после явного нажатия кнопки микрофона пользователем.',
        'Камера (Android / iOS): используется исключительно в момент сканирования QR-кода сопряжения с экрана Windows Host; фото и видео не сохраняются.',
        'Уведомления и фоновый режим: необходимы системе для поддержания стабильного аудиоканала и быстрого возврата аудиоролей при сворачивании.',
        'Локальная сеть (Wi-Fi / LAN): порт TCP 8765 используется только для прямого обмена между вашими устройствами.'
      ],
      privacy4Title: '4. Передача третьим лицам и облачные сервисы',
      privacy4Body: 'RemonteVoice не использует облачные релеи, сторонние аналитические SDK, рекламные сети и не отправляет аудио-, видео- или пользовательские данные разработчику или третьим лицам.',
      privacy5Title: '5. Удаление локальных данных и контакты',
      privacy5Body: 'Вы можете в любой момент удалить сохранённые сопряжения в окне приложения (кнопка сброса/отвязки устройства) или полностью очистить папку настроек при удалении приложения. По вопросам конфиденциальности и безопасности обращайтесь через трекер проекта на GitHub: github.com/smmisha/RemonteVoice/issues.'
    },
    uk: {
      metaTitleHome: 'RemonteVoice — телефон як мікрофон, навушники й екран для ПК по Wi-Fi',
      metaDescHome: 'Підключіть смартфон до Windows 10/11 у локальній мережі: віртуальний мікрофон для дзвінків, звук ПК у навушниках і перегляд екрана без хмари.',
      metaTitlePrivacy: 'Політика конфіденційності — RemonteVoice',
      metaDescPrivacy: 'Як RemonteVoice обробляє аудіо, екран і підключення: лише локальна мережа, без хмарних серверів, облікових записів чи аналітики.',
      navDownloads: 'Завантажити',
      navHowItWorks: 'Як працює',
      navSetup: 'Швидкий старт',
      navPrivacy: 'Приватність',
      heroTitle: 'Телефон як мікрофон, навушники та екран для ПК',
      heroLead: 'Передавайте голос зі смартфона в Discord, Zoom або ігри як окремий мікрофон Windows, слухайте системний звук у навушниках і за потреби переглядайте екран ПК — напряму по локальному Wi-Fi.',
      heroCtaDownload: 'Завантажити для Windows, Android та iPhone',
      heroCtaHow: 'Як це працює',
      heroReqWin: 'Windows 10 / 11 x64',
      heroReqAndroid: 'Android 8.0+',
      heroReqIos: 'iPhone (iOS 17+)',
      stageStatus: 'TLS · Порт 8765 · Локальна мережа',
      stageHostLabel: 'Робочий хост: DESKTOP-B8GGLVT',
      stageSubHost: 'Перевірка сертифіката з QR · без хмари та акаунтів',
      tabMic: 'Голос → ПК',
      tabAudio: 'Звук ПК → Навушники',
      tabScreen: 'Екран ПК',
      routes: {
        mic: {
          from: 'Мікрофон телефона',
          to: 'Віртуальний мікрофон Windows',
          spark: false,
          desc: '48 кГц PCM через TLS-канал надходить у системний віртуальний вхід. Вмикається й вимикається вручну однією кнопкою; фізичний мікрофон ноутбука можна приглушувати на час сеансу.'
        },
        audio: {
          from: 'Звук Windows (WASAPI)',
          to: 'Навушники телефона',
          spark: false,
          desc: 'Звук програм перехоплюється в локальній мережі без зайвих ехопетель. У разі обриву чи закриття хоста окремий захисний процес повертає попередні пристрої виводу Windows.'
        },
        screen: {
          from: 'Основний екран ПК',
          to: 'Вікно перегляду (до 1920×1200)',
          spark: true,
          desc: 'Працює лише за явного дозволу у Windows Host. Потік H.264 або JPEG не зберігається на диск і миттєво зупиняється під час згортання клієнта.'
        }
      },
      downloadsTitle: 'Завантажити RemonteVoice',
      downloadsLead: 'Для роботи потрібні два компоненти в одній локальній мережі: програма Host на Windows та клієнт на смартфоні.',
      winTitle: 'Windows 10 / 11 (x64)',
      winSub: 'Хост, віртуальний аудіодрайвер і QR-парування',
      winBadge: 'Реліз v0.1.52',
      winBody: 'Керує TLS-сервером, віртуальною аудіопарою, поверненням звуку й захистом ролей після відключення.',
      winFeat1: 'Віртуальний мікрофон і захоплення WASAPI без сторонніх мікшерів',
      winFeat2: 'Ізоляція динаміків ноутбука та відновлення пристроїв при обриві',
      winFeat3: 'Трансляція основного екрана лише за явним дозволом на хості',
      winStorePending: 'Microsoft Store — незабаром',
      winStoreReady: 'Отримати у Microsoft Store',
      winSetupBtn: 'Завантажити інсталятор (.exe)',
      winStoreHint: 'Єдиний інсталятор: сам встановлює RemonteVoice, правило брандмауера та підписаний аудіодрайвер (Voicemeeter Banana). Публікація в Microsoft Store на перевірці.',
      androidTitle: 'Android',
      androidSub: 'Клієнт для дзвінків, навушників та екрана ПК',
      androidBadge: 'APK v0.1.43',
      androidBody: 'Підключається через QR-код або збережену адресу хоста, підтримує фонове очікування й масштабування екрана.',
      androidFeat1: 'Швидке парування вбудованим QR-сканером або через посилання remontevoice://',
      androidFeat2: 'Ручне керування мікрофоном, гучністю та сповіщенням активного сеансу',
      androidFeat3: 'Відображення імені підключеного ПК і вибір зі списку хостів',
      androidBtn: 'Завантажити Android APK',
      androidCertPrefix: 'Сертифікат підпису SHA-256:',
      iosTitle: 'iPhone',
      iosSub: 'Нативний клієнт для iOS 17 і новіше',
      iosBadge: 'IPA v0.1.51',
      iosBody: 'Нативний клієнт для iPhone із QR-сканером, фоновим режимом очікування та переглядом екрана ПК.',
      iosFeat1: 'Зʼєднання через QR і локальну мережу без сторонніх серверів',
      iosFeat2: 'Передача голосу 48 kHz і фоновий аудіосеанс у навушниках',
      iosFeat3: 'Непідписаний IPA для встановлення через AltServer, Sideloadly або iReSign',
      iosBtn: 'Завантажити iOS IPA',
      iosSideloadLine: 'Непідписаний IPA — встановлюється через AltServer, Sideloadly або iReSign.',
      sizeUnitMb: 'МБ',
      copyHashLabel: 'Копіювати SHA-256',
      copiedLabel: 'Скопійовано',
      archTitle: 'Чому це працює надійно',
      archLead: 'Кожен напрямок аудіо та екран працюють у керованих локальних потоках без хмарного посередника.',
      arch1Title: 'Захист аудіопристроїв Windows',
      arch1Body: 'Перед стартом сеансу Host запамʼятовує початкові пристрої виводу, мікрофон і стан mute. У разі зникнення Wi-Fi чи аварійного завершення окремий сторожовий механізм повертає звук на ноутбук.',
      arch2Title: 'Без накопичення затримки та еха',
      arch2Body: 'Голос телефона й системний звук Windows розділені на незалежні канали. Переповнення буфера мікрофона не накопичує стару мову — дзвінок залишається синхронним.',
      arch3Title: 'Пряме зʼєднання з перевіркою відбитка',
      arch3Body: 'Під час сканування QR-коду смартфон фіксує SHA-256 відбиток TLS-сертифіката хоста. Підключення приймається лише на вибраному приватному IPv4-адаптері.',
      arch4Title: 'Працює в одному Wi-Fi та через мобільний хотспот',
      arch4Body: 'Якщо роутер ізолює пристрої, увімкніть мобільний хотспот Windows 10/11 та виберіть адресу адаптера 192.168.137.1 у списку Host.',
      setupTitle: 'Три кроки до першого дзвінка',
      setupLead: 'Налаштування триває кілька хвилин і не вимагає реєстрації.',
      step1Tag: 'Крок 1 · ПК',
      step1Title: 'Встановіть Windows Host',
      step1Body: 'Запустіть RemonteVoice-Setup-0.1.52.exe — інсталятор автоматично встановить програму, налаштує брандмауер і віртуальний аудіодрайвер (після першого встановлення драйвера перезавантажте ПК).',
      step2Tag: 'Крок 2 · Смартфон',
      step2Title: 'Відскануйте QR-код',
      step2Body: 'Натисніть «Новое сопряжение» у вікні Host, відкрийте RemonteVoice на Android або iPhone та наведіть камеру на QR-код чи вставте посилання remontevoice://pair.',
      step3Tag: 'Крок 3 · Дзвінок',
      step3Title: 'Оберіть мікрофон у програмі',
      step3Body: 'Підʼєднайте навушники до телефона. У Discord, Zoom чи браузері оберіть пристрій запису RemonteVoice Audio та вмикайте мікрофон у клієнті, коли говорите.',
      faqTitle: 'Часті запитання',
      faq1Q: 'Чому Windows SmartScreen запитує підтвердження під час запуску .exe інсталятора?',
      faq1A: 'Інсталятор зібрано з відкритого репозиторію й наразі поширюється без комерційного EV-сертифіката. Усередину вбудовано офіційно підписаний аудіодрайвер Voicemeeter Banana (працює з Secure Boot), а програма додає правило брандмауера для порту TCP <code>8765</code>. Повний SHA-256 наведено на сторінці.',
      faq2Q: 'Коли зʼявиться сторінка в Microsoft Store та як встановити версію для iPhone?',
      faq2A: 'Windows Host уже відправлено на перевірку до Microsoft Store — після публікації кнопка на цій сторінці одразу почне вести на Store. Для iPhone вже доступний непідписаний <code>RemonteVoice-iPhone-unsigned.ipa</code>, який встановлюється через AltServer, Sideloadly або iReSign.',
      faq3Q: 'Як оновлювати Android APK та навіщо вказано SHA-256 сертифіката?',
      faq3A: 'Публічний APK підписано постійним релізним ключем (пакет <code>dev.remontevoice.android</code>, відбиток сертифіката <code>24e7a3bf...41f22ed</code>). Збіг відбитка гарантує коректне оновлення майбутніх версій поверх чинного додатка без втрати збережених хостів.',
      faq4Q: 'Чи потрібен інтернет для роботи RemonteVoice?',
      faq4A: 'Ні. Після встановлення на ПК і телефон весь звук, керування та перегляд екрана передаються виключно всередині вашої локальної мережі Wi-Fi або мобільного хотспота.',
      footerCopy: 'Відкритий проєкт за ліцензією MIT. Працює в локальній мережі.',
      footerReleases: 'Усі релізи GitHub',
      footerRepo: 'Вихідний код',
      footerPrivacy: 'Політика конфіденційності',
      backHome: '← На головну',
      privacyTitle: 'Політика конфіденційності RemonteVoice',
      privacyUpdated: 'Оновлено 5 грудня 2026 р. · Версія продукту: Windows Host 0.1.52 / Android 0.1.43 / iOS 0.1.51',
      privacy1Title: '1. Загальні засади',
      privacy1Body: 'RemonteVoice — клієнт-серверний застосунок для передавання звуку та зображення в локальній мережі між компʼютером із Windows та вашим смартфоном. Проєкт не збирає телеметрію, рекламні ідентифікатори чи аналітику та не потребує облікового запису.',
      privacy2Title: '2. Які дані обробляються локально',
      privacy2List: [
        'Аудіопотік мікрофона телефона та системний звук Windows (PCM 48 кГц) передаються лише напряму між вашими пристроями через шифроване зʼєднання TLS у локальній мережі й не записуються на диск.',
        'Екран компʼютера транслюється лише за явного ввімкнення перемикача у Windows Host і зупиняється під час закриття перегляду або розриву зʼєднання; кадри не зберігаються у файлах.',
        'Локальні дані парування (імʼя пристрою, IP-адреса хоста, токени та SHA-256 відбиток сертифіката Host) зберігаються виключно на ваших пристроях (%APPDATA%\\RemonteVoice у Windows і захищене сховище Android/iOS).'
      ],
      privacy3Title: '3. Дозволи пристроїв',
      privacy3List: [
        'Мікрофон (Android / iOS): використовується для передавання вашого голосу на віртуальний мікрофон Windows лише після ручного ввімкнення кнопки мікрофона.',
        'Камера (Android / iOS): використовується виключно під час сканування QR-коду парування з екрана Windows Host; фото чи відео не зберігаються.',
        'Сповіщення та фоновий режим: потрібні системі для підтримки стабільного аудіоканалу та коректного відновлення аудіоролей.',
        'Локальна мережа (Wi-Fi / LAN): порт TCP 8765 використовується лише для прямого обміну між вашими пристроями.'
      ],
      privacy4Title: '4. Передання третім особам і хмарні сервіси',
      privacy4Body: 'RemonteVoice не використовує хмарних релеїв, сторонніх аналітичних SDK або рекламних мереж і не надсилає аудіо, зображення чи дані користувача розробнику або третім особам.',
      privacy5Title: '5. Видалення локальних даних і контакти',
      privacy5Body: 'Ви можете будь-коли видалити збережені парування у вікні застосунку або повністю очистити теку налаштувань під час деінсталяції. Із питань приватності звертайтеся через трекер проєкту на GitHub: github.com/smmisha/RemonteVoice/issues.'
    },
    en: {
      metaTitleHome: 'RemonteVoice — Phone as a wireless mic, headset and screen monitor for Windows',
      metaDescHome: 'Connect your smartphone to Windows 10/11 over local Wi-Fi: virtual call microphone, PC audio routed to phone headphones, and optional screen view with zero cloud.',
      metaTitlePrivacy: 'Privacy Policy — RemonteVoice',
      metaDescPrivacy: 'How RemonteVoice handles audio, screen sharing and pairing strictly on your local network without cloud servers, accounts or analytics.',
      navDownloads: 'Download',
      navHowItWorks: 'How it works',
      navSetup: 'Quick start',
      navPrivacy: 'Privacy',
      heroTitle: 'Turn your phone into a wireless mic, headset and PC screen view',
      heroLead: 'Send your phone microphone to Discord, Zoom, or games as a native Windows input, listen to PC audio in headphones, and inspect your main display directly over local Wi-Fi.',
      heroCtaDownload: 'Download for Windows, Android & iPhone',
      heroCtaHow: 'See how it connects',
      heroReqWin: 'Windows 10 / 11 x64',
      heroReqAndroid: 'Android 8.0+',
      heroReqIos: 'iPhone (iOS 17+)',
      stageStatus: 'TLS · Port 8765 · Local Wi-Fi',
      stageHostLabel: 'Active Host: DESKTOP-B8GGLVT',
      stageSubHost: 'QR-pinned TLS fingerprint · no cloud or sign-in required',
      tabMic: 'Voice → PC',
      tabAudio: 'PC Audio → Headset',
      tabScreen: 'PC Display',
      routes: {
        mic: {
          from: 'Phone Microphone',
          to: 'Windows Virtual Input',
          spark: false,
          desc: '48 kHz PCM streams over TLS into a dedicated virtual Windows capture endpoint. Controlled by an explicit mute button; the laptop built-in mic can auto-mute during calls.'
        },
        audio: {
          from: 'Windows Audio (WASAPI)',
          to: 'Phone Headphones',
          spark: false,
          desc: 'Desktop playback routes straight to your phone over LAN with echo isolation. On disconnect or app exit, a guarded recovery helper restores original speakers and mute states.'
        },
        screen: {
          from: 'Primary Windows Display',
          to: 'Viewer (up to 1920×1200)',
          spark: true,
          desc: 'Requires explicit permission toggled inside Windows Host. H.264 / JPEG frames stay strictly in memory, never touch disk, and stop immediately on background or disconnect.'
        }
      },
      downloadsTitle: 'Download RemonteVoice',
      downloadsLead: 'Install both halves on the same local network: the Host companion on Windows and the mobile client on your phone.',
      winTitle: 'Windows 10 / 11 (x64)',
      winSub: 'Host app, virtual audio driver and QR pairing',
      winBadge: 'Release v0.1.52',
      winBody: 'Runs the pinned TLS server, virtual audio pair, loopback routing, and fail-safe endpoint restoration.',
      winFeat1: 'Dedicated virtual microphone & WASAPI playback without extra mixers',
      winFeat2: 'Hides/restores default laptop audio endpoints cleanly on disconnect',
      winFeat3: 'Opt-in primary screen sharing while connected',
      winStorePending: 'Microsoft Store — Coming Soon',
      winStoreReady: 'Get it from Microsoft Store',
      winSetupBtn: 'Download Installer (.exe)',
      winStoreHint: 'All-in-one installer: installs RemonteVoice, firewall rule, and signed virtual audio driver (Voicemeeter Banana). Microsoft Store submission is in review.',
      androidTitle: 'Android',
      androidSub: 'Mobile client for voice, audio and screen view',
      androidBadge: 'APK v0.1.43',
      androidBody: 'Pairs via QR code or saved host address, keeps foreground audio reliable, and supports fullscreen pinch-to-zoom display view.',
      androidFeat1: 'Instant QR scanner pairing or remontevoice:// link paste',
      androidFeat2: 'Manual mic toggle, playback routing, and persistent status notification',
      androidFeat3: 'Displays PC hostname and supports switching between saved PCs',
      androidBtn: 'Download Android APK',
      androidCertPrefix: 'Signer Cert SHA-256:',
      iosTitle: 'iPhone',
      iosSub: 'Native client for iOS 17 and later',
      iosBadge: 'IPA v0.1.51',
      iosBody: 'Native iPhone client with QR pairing, background standby connectivity, and PC screen viewer.',
      iosFeat1: 'Direct QR & LAN connection with zero intermediate cloud relay',
      iosFeat2: '48 kHz voice capture and background headphone playback',
      iosFeat3: 'Unsigned IPA for sideloading with AltServer, Sideloadly, or iReSign',
      iosBtn: 'Download iOS IPA',
      iosSideloadLine: 'Unsigned IPA — sideload with AltServer, Sideloadly, or iReSign.',
      sizeUnitMb: 'MB',
      copyHashLabel: 'Copy SHA-256',
      copiedLabel: 'Copied',
      archTitle: 'Engineered for predictable calls',
      archLead: 'Every audio direction and optional screen feed runs over isolated, bounded local channels.',
      arch1Title: 'Fail-safe Windows endpoint recovery',
      arch1Body: 'Before starting a call, Host journals your active speakers, microphone, and mute state. If Wi-Fi drops or the session closes unexpectedly, a separate recovery guard restores laptop audio automatically.',
      arch2Title: 'Bounded queues with zero cloud hops',
      arch2Body: 'Phone voice and PC loopback run on separate streams so buffered audio never spirals into seconds of lag. Stale voice frames drop cleanly when connectivity spikes.',
      arch3Title: 'Certificate-pinned LAN transport',
      arch3Body: 'Scanning the Host QR code pins its SHA-256 TLS certificate fingerprint on your phone. Host listens strictly on the selected private IPv4 adapter.',
      arch4Title: 'Works on home Wi-Fi or Windows Hotspot',
      arch4Body: 'If router client isolation blocks direct traffic, enable Windows Mobile Hotspot and pick the 192.168.137.1 adapter right inside Host.',
      setupTitle: 'Up and running in three steps',
      setupLead: 'No account registration or external server setup required.',
      step1Tag: 'Step 1 · PC',
      step1Title: 'Install Windows Host',
      step1Body: 'Run RemonteVoice-Setup-0.1.52.exe — the installer automatically sets up the app, private-network firewall rule, and virtual audio driver (reboot once after first driver setup).',
      step2Tag: 'Step 2 · Phone',
      step2Title: 'Scan the Host QR code',
      step2Body: 'Click New Pairing in Windows Host, open RemonteVoice on Android or iPhone, and scan the QR code or paste the remontevoice://pair link.',
      step3Tag: 'Step 3 · Call',
      step3Title: 'Select the virtual mic',
      step3Body: 'Plug headphones into your phone. Select RemonteVoice Audio as your microphone in Discord, Zoom, or your browser, and unmute on the phone whenever you speak.',
      faqTitle: 'Frequently asked questions',
      faq1Q: 'Why does Windows SmartScreen prompt on the .exe installer?',
      faq1A: 'The standalone setup package is built from the open repository without a commercial EV code-signing certificate. It bundles the officially signed Voicemeeter Banana virtual audio driver (Secure Boot compatible) and adds a local firewall rule on TCP port <code>8765</code>. Full SHA-256 digests are listed right on the download card.',
      faq2Q: 'When will the Microsoft Store link go live and how do I install on iPhone?',
      faq2A: 'The Windows Host Microsoft Store submission is currently in review and will link directly here once approved. For iPhone, the unsigned <code>RemonteVoice-iPhone-unsigned.ipa</code> is available for download and can be sideloaded via AltServer, Sideloadly, or iReSign.',
      faq3Q: 'How should I verify Android APK updates?',
      faq3A: 'The release APK uses application ID <code>dev.remontevoice.android</code> and a persistent release signing key (certificate SHA-256 <code>24e7a3bf...41f22ed</code>). Matching fingerprints ensure future releases update cleanly over existing installs without losing paired hosts.',
      faq4Q: 'Does RemonteVoice require an internet connection?',
      faq4A: 'No. Once installed on your PC and smartphone, all audio, control frames, and optional display frames travel strictly inside your local Wi-Fi network or Windows Mobile Hotspot.',
      footerCopy: 'Open-source MIT project. Local network transport only.',
      footerReleases: 'GitHub Releases',
      footerRepo: 'Source Code',
      footerPrivacy: 'Privacy Policy',
      backHome: '← Back to overview',
      privacyTitle: 'RemonteVoice Privacy Policy',
      privacyUpdated: 'Effective December 5, 2026 · Versions: Windows Host 0.1.52 / Android 0.1.43 / iOS 0.1.51',
      privacy1Title: '1. Overview',
      privacy1Body: 'RemonteVoice connects a Windows PC and a smartphone directly over your local Wi-Fi network for bidirectional audio and optional screen preview. The software does not collect telemetry, advertising identifiers, or usage analytics and does not require user accounts.',
      privacy2Title: '2. Local Data Processing',
      privacy2List: [
        'Phone microphone audio and Windows playback audio (48 kHz PCM) travel exclusively over a TLS-encrypted local network socket between your paired devices and are never written to disk.',
        'Computer screen frames are transmitted only when you explicitly turn on screen sharing in Windows Host, and stop immediately when minimized, closed, or disconnected; no frames are persisted.',
        'Pairing metadata (device name, local host IPv4 address, bearer token, and pinned Host TLS certificate SHA-256) stays strictly on your own devices (%APPDATA%\\RemonteVoice on Windows and app-private storage on Android/iOS).'
      ],
      privacy3Title: '3. Device Permissions',
      privacy3List: [
        'Microphone (Android / iOS): used solely to capture voice for the Windows virtual microphone when you tap Unmute.',
        'Camera (Android / iOS): requested only when scanning the pairing QR code shown by Windows Host; images are processed in memory and discarded immediately.',
        'Foreground Service & Notifications: maintains continuous audio transport and clean device role restoration when switching apps.',
        'Local Network (Wi-Fi / LAN): TCP port 8765 communicates strictly within your local subnet.'
      ],
      privacy4Title: '4. Third Parties & Cloud Storage',
      privacy4Body: 'RemonteVoice contains no third-party ad networks, analytics SDKs, or cloud relay servers. Neither audio streams nor screen images leave your local network.',
      privacy5Title: '5. Deleting Data & Contact',
      privacy5Body: 'You can revoke paired devices anytime inside the app or remove stored configuration files during uninstallation. Privacy questions and security reports can be submitted via GitHub Issues: github.com/smmisha/RemonteVoice/issues.'
    }
  };

  let currentReleases = DEFAULT_RELEASES;
  let currentLang = detectInitialLang();
  let currentRoute = 'mic';

  function detectInitialLang() {
    const params = new URLSearchParams(window.location.search);
    const paramLang = (params.get('lang') || '').toLowerCase();
    if (SUPPORTED_LANGS.includes(paramLang)) {
      try { localStorage.setItem(STORAGE_KEY, paramLang); } catch (_) {}
      return paramLang;
    }
    try {
      const saved = (localStorage.getItem(STORAGE_KEY) || '').toLowerCase();
      if (SUPPORTED_LANGS.includes(saved)) return saved;
    } catch (_) {}
    const langs = navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language || 'en'];
    for (const raw of langs) {
      const l = String(raw || '').toLowerCase();
      if (l.startsWith('uk')) return 'uk';
      if (l.startsWith('ru') || l.startsWith('be') || l.startsWith('kk')) return 'ru';
      if (l.startsWith('en')) return 'en';
    }
    return 'en';
  }

  function formatSize(bytes, lang) {
    const mb = (bytes / (1024 * 1024)).toFixed(1);
    const unit = I18N[lang].sizeUnitMb;
    return `${mb} ${unit}`;
  }

  function shortHash(hash) {
    if (!hash || hash.length < 16) return hash || '';
    return `${hash.slice(0, 8)}…${hash.slice(-8)}`;
  }

  function updateCrossLinks(lang) {
    document.querySelectorAll('[data-page-link]').forEach((link) => {
      const target = link.getAttribute('data-page-link');
      if (!target) return;
      const hashIdx = target.indexOf('#');
      const base = hashIdx >= 0 ? target.slice(0, hashIdx) : target;
      const anchor = hashIdx >= 0 ? target.slice(hashIdx) : '';
      link.setAttribute('href', `${base}?lang=${lang}${anchor}`);
    });
  }

  function applyReleases(releases) {
    const t = I18N[currentLang];
    const win = releases.windows || DEFAULT_RELEASES.windows;
    const and = releases.android || DEFAULT_RELEASES.android;

    const winSetupLink = document.getElementById('win-setup-link');
    if (winSetupLink) {
      winSetupLink.href = win.setupUrl;
      winSetupLink.setAttribute('download', win.setupFile);
    }

    const winSetupSize = document.getElementById('win-setup-size');
    if (winSetupSize) {
      winSetupSize.textContent = `${win.version} · ${formatSize(win.setupBytes, currentLang)}`;
    }

    const winHashBtn = document.getElementById('win-sha-btn');
    if (winHashBtn) {
      winHashBtn.dataset.hash = win.setupSha256;
      const span = winHashBtn.querySelector('[data-hash-label]');
      if (span) span.textContent = `SHA-256: ${shortHash(win.setupSha256)}`;
    }

    const storeBtn = document.getElementById('win-store-btn');
    const storeLabel = document.getElementById('win-store-label');
    if (storeBtn && storeLabel) {
      if (win.msStoreUrl && /^https:\/\//i.test(win.msStoreUrl)) {
        storeBtn.setAttribute('href', win.msStoreUrl);
        storeBtn.setAttribute('target', '_blank');
        storeBtn.setAttribute('rel', 'noopener noreferrer');
        storeBtn.classList.remove('is-pending');
        storeBtn.removeAttribute('aria-disabled');
        storeLabel.textContent = t.winStoreReady;
      } else {
        storeBtn.removeAttribute('href');
        storeBtn.removeAttribute('target');
        storeBtn.removeAttribute('rel');
        storeBtn.classList.add('is-pending');
        storeBtn.setAttribute('aria-disabled', 'true');
        storeLabel.textContent = t.winStorePending;
      }
    }

    const apkLink = document.getElementById('android-apk-link');
    if (apkLink) {
      apkLink.href = and.apkUrl;
      apkLink.setAttribute('download', and.apkFile);
    }

    const andSize = document.getElementById('android-apk-size');
    if (andSize) {
      andSize.textContent = `${and.version} · ${formatSize(and.apkBytes, currentLang)}`;
    }

    const andHashBtn = document.getElementById('android-sha-btn');
    if (andHashBtn) {
      andHashBtn.dataset.hash = and.apkSha256;
      const span = andHashBtn.querySelector('[data-hash-label]');
      if (span) span.textContent = `SHA-256: ${shortHash(and.apkSha256)}`;
    }

    const certEl = document.getElementById('android-cert-line');
    if (certEl) {
      certEl.textContent = `${t.androidCertPrefix} ${shortHash(and.certSha256)} (${and.packageId})`;
    }

    const ios = releases.ios || DEFAULT_RELEASES.ios;
    const iosLink = document.getElementById('ios-ipa-link');
    if (iosLink && ios.ipaUrl) {
      iosLink.href = ios.ipaUrl;
      iosLink.setAttribute('download', ios.ipaFile || 'RemonteVoice-iPhone-unsigned.ipa');
    }

    const iosSize = document.getElementById('ios-ipa-size');
    if (iosSize && ios.ipaBytes) {
      iosSize.textContent = `${ios.version || '0.1.51'} · ${formatSize(ios.ipaBytes, currentLang)}`;
    }

    const iosHashBtn = document.getElementById('ios-sha-btn');
    if (iosHashBtn && ios.ipaSha256) {
      iosHashBtn.dataset.hash = ios.ipaSha256;
      const span = iosHashBtn.querySelector('[data-hash-label]');
      if (span) span.textContent = `SHA-256: ${shortHash(ios.ipaSha256)}`;
    }
  }

  function renderRoute(routeKey) {
    currentRoute = routeKey;
    const t = I18N[currentLang];
    const data = t.routes[routeKey] || t.routes.mic;

    document.querySelectorAll('[data-route-tab]').forEach((btn) => {
      const selected = btn.getAttribute('data-route-tab') === routeKey;
      btn.setAttribute('aria-selected', selected ? 'true' : 'false');
    });

    const fromEl = document.getElementById('route-from');
    const toEl = document.getElementById('route-to');
    const wireEl = document.getElementById('route-wire');
    const descEl = document.getElementById('route-desc');

    if (fromEl) fromEl.textContent = data.from;
    if (toEl) toEl.textContent = data.to;
    if (wireEl) wireEl.classList.toggle('is-spark', Boolean(data.spark));
    if (descEl) descEl.textContent = data.desc;
  }

  function applyLanguage(lang, updateUrl) {
    if (!SUPPORTED_LANGS.includes(lang)) lang = 'en';
    currentLang = lang;
    const t = I18N[lang];
    document.documentElement.lang = lang;

    try { localStorage.setItem(STORAGE_KEY, lang); } catch (_) {}

    if (updateUrl) {
      const url = new URL(window.location.href);
      url.searchParams.set('lang', lang);
      window.history.replaceState({}, '', url.toString());
    }

    const isPrivacy = document.body.dataset.page === 'privacy';
    document.title = isPrivacy ? t.metaTitlePrivacy : t.metaTitleHome;
    const metaDesc = document.querySelector('meta[name="description"]');
    if (metaDesc) {
      metaDesc.setAttribute('content', isPrivacy ? t.metaDescPrivacy : t.metaDescHome);
    }

    document.querySelectorAll('[data-lang-btn]').forEach((btn) => {
      btn.setAttribute('aria-pressed', btn.getAttribute('data-lang-btn') === lang ? 'true' : 'false');
    });

    document.querySelectorAll('[data-i18n]').forEach((el) => {
      const key = el.getAttribute('data-i18n');
      if (key && typeof t[key] === 'string') {
        el.textContent = t[key];
      }
    });

    document.querySelectorAll('[data-i18n-html]').forEach((el) => {
      const key = el.getAttribute('data-i18n-html');
      if (key && typeof t[key] === 'string') {
        el.innerHTML = t[key];
      }
    });

    document.querySelectorAll('[data-i18n-list]').forEach((el) => {
      const key = el.getAttribute('data-i18n-list');
      const items = key && Array.isArray(t[key]) ? t[key] : null;
      if (items) {
        el.innerHTML = '';
        items.forEach((text) => {
          const li = document.createElement('li');
          li.textContent = text;
          el.appendChild(li);
        });
      }
    });

    document.querySelectorAll('[data-i18n-title]').forEach((el) => {
      const key = el.getAttribute('data-i18n-title');
      if (key && typeof t[key] === 'string') {
        el.setAttribute('title', t[key]);
      }
    });

    updateCrossLinks(lang);
    applyReleases(currentReleases);
    renderRoute(currentRoute);
  }

  function bindEvents() {
    document.querySelectorAll('[data-lang-btn]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const nextLang = btn.getAttribute('data-lang-btn');
        if (nextLang) applyLanguage(nextLang, true);
      });
    });

    document.querySelectorAll('[data-route-tab]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const key = btn.getAttribute('data-route-tab');
        if (key) renderRoute(key);
      });
    });

    document.querySelectorAll('.copy-hash').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const hash = btn.dataset.hash || '';
        const span = btn.querySelector('[data-hash-label]');
        if (!hash || !span) return;
        const original = `SHA-256: ${shortHash(hash)}`;
        try {
          await navigator.clipboard.writeText(hash);
          span.textContent = I18N[currentLang].copiedLabel;
          setTimeout(() => {
            span.textContent = original;
          }, 1800);
        } catch (_) {
          span.textContent = hash.slice(0, 16);
        }
      });
    });
  }

  async function init() {
    bindEvents();
    applyLanguage(currentLang, false);
    try {
      const response = await fetch('./releases.json', { cache: 'no-store' });
      if (response.ok) {
        currentReleases = await response.json();
        applyReleases(currentReleases);
      }
    } catch (_) {
      // Static file:// preview falls back gracefully to DEFAULT_RELEASES.
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
