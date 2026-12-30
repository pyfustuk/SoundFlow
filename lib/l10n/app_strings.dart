enum AppLocale {
  uk('uk', 'Українська'),
  ru('ru', 'Русский'),
  en('en', 'English');

  const AppLocale(this.code, this.displayName);
  final String code;
  final String displayName;

  static AppLocale fromCode(String? code) {
    for (final l in values) {
      if (l.code == code) return l;
    }
    return AppLocale.uk;
  }
}

class AppStrings {
  AppStrings(this.locale);

  final AppLocale locale;

  String _pick({required String uk, required String ru, required String en}) {
    switch (locale) {
      case AppLocale.uk:
        return uk;
      case AppLocale.ru:
        return ru;
      case AppLocale.en:
        return en;
    }
  }

  // Navigation tabs
  String get tabFeed => _pick(uk: 'Пошук', ru: 'Поиск', en: 'Discover');
  String get tabLibrary => _pick(uk: 'Медіатека', ru: 'Медиатека', en: 'Library');
  String get tabPlaylists => _pick(uk: 'Плейлисти', ru: 'Плейлисты', en: 'Playlists');
  String get tabSettings => _pick(uk: 'Налаштування', ru: 'Настройки', en: 'Settings');

  // Common actions
  String get cancel => _pick(uk: 'Скасувати', ru: 'Отмена', en: 'Cancel');
  String get add => _pick(uk: 'Додати', ru: 'Добавить', en: 'Add');
  String get create => _pick(uk: 'Створити', ru: 'Создать', en: 'Create');
  String get delete => _pick(uk: 'Видалити', ru: 'Удалить', en: 'Delete');
  String get paste => _pick(uk: 'Вставити', ru: 'Вставить', en: 'Paste');
  String get retry => _pick(uk: 'Повторити', ru: 'Повторить', en: 'Retry');
  String get close => _pick(uk: 'Закрити', ru: 'Закрыть', en: 'Close');

  // Library tab
  String get addLinkButton => _pick(
        uk: 'Додати посилання',
        ru: 'Добавить ссылку',
        en: 'Add link',
      );
  String get addFromDeviceButton => _pick(
        uk: 'З пристрою',
        ru: 'С устройства',
        en: 'From device',
      );
  String importedLocalTracks(int count) => _pick(
        uk: 'Додано з пристрою: $count',
        ru: 'Добавлено с устройства: $count',
        en: 'Imported from device: $count',
      );
  String get localFileLabel => _pick(
        uk: 'Локальний файл',
        ru: 'Локальный файл',
        en: 'Local file',
      );
  String get searchTracksHint => _pick(
        uk: 'Пошук за назвою або автором...',
        ru: 'Поиск по названию или автору...',
        en: 'Search by title or artist...',
      );
  String get offlineBadge => _pick(uk: 'Офлайн', ru: 'Офлайн', en: 'Offline');
  String get streamingBadge => _pick(uk: 'Мережа', ru: 'Сеть', en: 'Stream');
  String get tracksEmptyTitle => _pick(
        uk: 'Медіатека порожня',
        ru: 'Медиатека пуста',
        en: 'Library is empty',
      );
  String get tracksEmptySubtitle => _pick(
        uk: 'Натисніть «+ Додати посилання» або поділіться треком із YouTube, SoundCloud чи TikTok у SoundFlow.',
        ru: 'Нажмите «+ Добавить ссылку» или поделитесь треком из YouTube, SoundCloud или TikTok в SoundFlow.',
        en: 'Tap "+ Add link" or share a track from YouTube, SoundCloud, or TikTok to SoundFlow.',
      );
  String get noSearchResults => _pick(
        uk: 'Нічого не знайдено за вашим запитом.',
        ru: 'По вашему запросу ничего не найдено.',
        en: 'No tracks match your search.',
      );
  String get addTrackDialogTitle => _pick(
        uk: 'Додати трек за посиланням',
        ru: 'Добавить трек по ссылке',
        en: 'Add track by link',
      );
  String get linkInputHint => _pick(
        uk: 'YouTube, SoundCloud, TikTok або прямий аудіо-URL',
        ru: 'YouTube, SoundCloud, TikTok или прямой аудио-URL',
        en: 'YouTube, SoundCloud, TikTok, or direct audio URL',
      );
  String get invalidUrlError => _pick(
        uk: 'Введіть коректне посилання (http/https).',
        ru: 'Введите корректную ссылку (http/https).',
        en: 'Enter a valid http/https URL.',
      );
  String get extractingTrack => _pick(
        uk: 'Отримуємо аудіопотік...',
        ru: 'Извлекаем аудиопоток...',
        en: 'Extracting audio stream...',
      );
  String trackAdded(String title) => _pick(
        uk: 'Додано: $title',
        ru: 'Добавлено: $title',
        en: 'Added: $title',
      );
  String get downloadingOffline => _pick(
        uk: 'Завантажуємо в офлайн...',
        ru: 'Загружаем в офлайн...',
        en: 'Downloading offline...',
      );
  String get downloadComplete => _pick(
        uk: 'Трек збережено для офлайну',
        ru: 'Трек сохранён для офлайна',
        en: 'Track saved for offline playback',
      );
  String get saveOffline => _pick(
        uk: 'Зберегти офлайн',
        ru: 'Сохранить офлайн',
        en: 'Save offline',
      );
  String get savedOffline => _pick(
        uk: 'Збережено офлайн',
        ru: 'Сохранено офлайн',
        en: 'Saved offline',
      );
  String get removeOfflineCopy => _pick(
        uk: 'Видалити офлайн-файл',
        ru: 'Удалить офлайн-файл',
        en: 'Remove offline file',
      );
  String get addToPlaylistAction => _pick(
        uk: 'Додати до плейлиста',
        ru: 'Добавить в плейлист',
        en: 'Add to playlist',
      );
  String get addedToPlaylist => _pick(
        uk: 'Додано до плейлиста',
        ru: 'Добавлено в плейлист',
        en: 'Added to playlist',
      );
  String get removeTrackAction => _pick(
        uk: 'Видалити з медіатеки',
        ru: 'Удалить из медиатеки',
        en: 'Remove from library',
      );
  String tracksCountLabel(int count) => _pick(
        uk: 'Треків: $count',
        ru: 'Треков: $count',
        en: '$count tracks',
      );

  // Playlists tab
  String get newPlaylistButton => _pick(
        uk: 'Новий плейлист',
        ru: 'Новый плейлист',
        en: 'New playlist',
      );
  String get importYoutubePlaylistButton => _pick(
        uk: 'Імпорт з YouTube',
        ru: 'Импорт с YouTube',
        en: 'Import YouTube',
      );
  String get createPlaylistTitle => _pick(
        uk: 'Створити плейлист',
        ru: 'Создать плейлист',
        en: 'Create playlist',
      );
  String get playlistNameHint => _pick(
        uk: 'Назва плейлиста',
        ru: 'Название плейлиста',
        en: 'Playlist name',
      );
  String get importPlaylistTitle => _pick(
        uk: 'Імпорт плейлиста YouTube',
        ru: 'Импорт плейлиста YouTube',
        en: 'Import YouTube playlist',
      );
  String get playlistUrlHint => _pick(
        uk: 'Вставте посилання на плейлист YouTube',
        ru: 'Вставьте ссылку на плейлист YouTube',
        en: 'Paste YouTube playlist URL',
      );
  String get importingPlaylist => _pick(
        uk: 'Імпортуємо плейлист...',
        ru: 'Импортируем плейлист...',
        en: 'Importing playlist...',
      );
  String playlistImported(String name, int count) => _pick(
        uk: 'Імпортовано «$name» ($count треків)',
        ru: 'Импортирован «$name» ($count треков)',
        en: 'Imported "$name" ($count tracks)',
      );
  String get playlistsEmptyTitle => _pick(
        uk: 'Немає плейлистів',
        ru: 'Нет плейлистов',
        en: 'No playlists yet',
      );
  String get playlistsEmptySubtitle => _pick(
        uk: 'Створіть власну добірку або імпортуйте готовий плейлист із YouTube.',
        ru: 'Создайте свою подборку или импортируйте готовый плейлист с YouTube.',
        en: 'Create your own collection or import an existing YouTube playlist.',
      );
  String get playlistEmptyTracks => _pick(
        uk: 'Плейлист порожній. Додайте треки з медіатеки.',
        ru: 'Плейлист пуст. Добавьте треки из медиатеки.',
        en: 'Playlist is empty. Add tracks from your library.',
      );
  String get selectTracksTitle => _pick(
        uk: 'Додати треки',
        ru: 'Добавить треки',
        en: 'Add tracks',
      );
  String get playAll => _pick(uk: 'Грати все', ru: 'Слушать всё', en: 'Play all');
  String get removeFromPlaylist => _pick(
        uk: 'Прибрати з плейлиста',
        ru: 'Убрать из плейлиста',
        en: 'Remove from playlist',
      );

  // Settings tab
  String get languageLabel => _pick(uk: 'Мова інтерфейсу', ru: 'Язык интерфейса', en: 'Language');
  String get audioQualityTitle => _pick(
        uk: 'Якість аудіо',
        ru: 'Качество аудио',
        en: 'Audio quality',
      );
  String get quality64Title => _pick(
        uk: 'Економія трафіку (64 kbps)',
        ru: 'Экономия трафика (64 kbps)',
        en: 'Data saver (64 kbps)',
      );
  String get quality64Subtitle => _pick(
        uk: 'Для слабкого Wi-Fi та мобільної мережі',
        ru: 'Для слабого Wi-Fi и мобильной сети',
        en: 'Optimized for weak Wi-Fi and mobile data',
      );
  String get quality160Title => _pick(
        uk: 'Висока якість (160 kbps)',
        ru: 'Высокое качество (160 kbps)',
        en: 'High quality (160 kbps)',
      );
  String get quality160Subtitle => _pick(
        uk: 'Максимальна деталізація .m4a / .opus',
        ru: 'Максимальная детализация .m4a / .opus',
        en: 'Rich .m4a / .opus audio fidelity',
      );
  String get autoCacheTitle => _pick(
        uk: 'Автоматично кешувати треки для офлайну',
        ru: 'Автоматически кэшировать треки для офлайна',
        en: 'Automatically cache tracks for offline',
      );
  String get autoCacheSubtitle => _pick(
        uk: 'Завантажувати аудіо й обкладинку одразу після додавання',
        ru: 'Скачивать аудио и обложку сразу после добавления',
        en: 'Download audio and cover art right after adding',
      );
  String get storageSectionTitle => _pick(
        uk: 'Сховище та кеш',
        ru: 'Хранилище и кэш',
        en: 'Storage & cache',
      );
  String get cacheSizeLabel => _pick(
        uk: 'Розмір офлайн-кешу',
        ru: 'Размер офлайн-кэша',
        en: 'Offline cache size',
      );
  String get clearCacheButton => _pick(
        uk: 'Очистити кеш',
        ru: 'Очистить кэш',
        en: 'Clear cache',
      );
  String get cacheCleared => _pick(
        uk: 'Офлайн-кеш очищено',
        ru: 'Офлайн-кэш очищен',
        en: 'Offline cache cleared',
      );
  String get aboutSectionTitle => _pick(
        uk: 'Про додаток',
        ru: 'О приложении',
        en: 'About',
      );
  String get appVersionLabel => _pick(
        uk: 'Версія додатку',
        ru: 'Версия приложения',
        en: 'App version',
      );
  String get extractorEngineLabel => _pick(
        uk: 'Движок витягування',
        ru: 'Движок извлечения',
        en: 'Extraction engine',
      );
  String get updateEngineButton => _pick(
        uk: 'Оновити двигун завантаження',
        ru: 'Обновить движок загрузки',
        en: 'Update download engine',
      );
  String get updatingEngine => _pick(
        uk: 'Оновлюємо yt-dlp...',
        ru: 'Обновляем yt-dlp...',
        en: 'Updating yt-dlp...',
      );
  String get engineUpdated => _pick(
        uk: 'Двигун yt-dlp оновлено',
        ru: 'Движок yt-dlp обновлён',
        en: 'yt-dlp engine updated',
      );
  String get engineUpToDate => _pick(
        uk: 'Встановлено актуальну версію двигуна',
        ru: 'Установлена актуальная версия движка',
        en: 'Engine is already up to date',
      );
  String downloadFailedReason(String title) => _pick(
        uk: 'Помилка завантаження «$title»',
        ru: 'Ошибка загрузки «$title»',
        en: 'Failed to download "$title"',
      );
  String get tryAgain => _pick(
        uk: 'Спробувати ще раз',
        ru: 'Попробовать ещё раз',
        en: 'Try again',
      );
  String get copyLog => _pick(
        uk: 'Скопіювати лог',
        ru: 'Скопировать лог',
        en: 'Copy log',
      );
  String get logCopied => _pick(
        uk: 'Лог скопійовано',
        ru: 'Лог скопирован',
        en: 'Log copied',
      );
  String get errorDetailsTitle => _pick(
        uk: 'Помилка завантаження',
        ru: 'Ошибка загрузки',
        en: 'Download error',
      );
  String get stageExtracting => _pick(
        uk: 'Отримання даних...',
        ru: 'Получение данных...',
        en: 'Fetching info...',
      );
  String stageDownloading(int pct) => _pick(
        uk: 'Завантаження $pct%',
        ru: 'Загрузка $pct%',
        en: 'Downloading $pct%',
      );
  String get stageDone => _pick(
        uk: 'Готово',
        ru: 'Готово',
        en: 'Done',
      );

  // Feed & Analytics
  String get quickPicksTitle => _pick(
        uk: 'Швидкий доступ',
        ru: 'Быстрый доступ',
        en: 'Quick picks',
      );
  String get tasteAnalyticsTitle => _pick(
        uk: 'Аналітика смаку',
        ru: 'Аналитика вкуса',
        en: 'Taste analytics',
      );
  String get recommendedForYou => _pick(
        uk: 'Підібрано для тебе',
        ru: 'Подобрано для вас',
        en: 'Made for you',
      );
  String get recentlyPlayedTitle => _pick(
        uk: 'Нещодавно слухали',
        ru: 'Недавно слушали',
        en: 'Recently played',
      );
  String get topArtistLabel => _pick(
        uk: 'Топ-виконавець',
        ru: 'Топ-исполнитель',
        en: 'Top artist',
      );
  String get listenedLabel => _pick(
        uk: 'Прослухано',
        ru: 'Прослушано',
        en: 'Listened',
      );
  String get completionRateLabel => _pick(
        uk: 'Дослухано',
        ru: 'Дослушано',
        en: 'Completed',
      );
  String get vibeTagsLabel => _pick(
        uk: 'Ваш стиль',
        ru: 'Ваш стиль',
        en: 'Your vibe',
      );
  String minutesUnit(int mins) => _pick(
        uk: '$mins хв',
        ru: '$mins мин',
        en: '$mins min',
      );
  String get refreshFeed => _pick(
        uk: 'Оновити підбірку',
        ru: 'Обновить подборку',
        en: 'Refresh mix',
      );
  String get loadingRecommendations => _pick(
        uk: 'Аналізуємо смаки та шукаємо нові треки...',
        ru: 'Анализируем вкусы и ищем новые треки...',
        en: 'Analyzing taste and finding new tracks...',
      );
  String get noRecommendationsYet => _pick(
        uk: 'Послухайте треки або натисніть «Оновити підбірку», щоб знайти нову музику під ваш смак.',
        ru: 'Послушайте треки или нажмите «Обновить подборку», чтобы подобрать новую музыку под ваш вкус.',
        en: 'Listen to tracks or tap "Refresh mix" to discover music tailored to your taste.',
      );
  String reasonBasedOnArtist(String artist) => _pick(
        uk: 'Тому що ви слухали $artist',
        ru: 'Потому что вы слушали $artist',
        en: 'Because you listen to $artist',
      );
  String reasonSimilarToTrack(String title) => _pick(
        uk: 'Схоже на «$title»',
        ru: 'Похоже на «$title»',
        en: 'Similar to "$title"',
      );
  String reasonBasedOnVibe(String vibe) => _pick(
        uk: 'Ваш стиль: $vibe',
        ru: 'Ваш стиль: $vibe',
        en: 'Matches vibe: $vibe',
      );
  String get reasonFreshPick => _pick(
        uk: 'Свіжа знахідка для вас',
        ru: 'Свежая находка для вас',
        en: 'Fresh discovery for you',
      );
  String get feedEmptyLibraryHint => _pick(
        uk: 'Додайте перші треки по посиланню або з пристрою — стрічка і рекомендації підлаштуються автоматично.',
        ru: 'Добавьте первые треки по ссылке или с устройства — лента и рекомендации подстроятся автоматически.',
        en: 'Add your first tracks by link or from device — your feed and recommendations adapt automatically.',
      );

  // Queue
  String get queueTitle => _pick(
        uk: 'Черга відтворення',
        ru: 'Очередь воспроизведения',
        en: 'Play queue',
      );
  String get playNextAction => _pick(
        uk: 'Грати наступним',
        ru: 'Играть следующим',
        en: 'Play next',
      );
  String get addToQueueAction => _pick(
        uk: 'Додати в чергу',
        ru: 'Добавить в очередь',
        en: 'Add to queue',
      );
  String get queuePlaylistAction => _pick(
        uk: 'У чергу',
        ru: 'В очередь',
        en: 'Queue',
      );
  String get addedToQueue => _pick(
        uk: 'Додано в чергу',
        ru: 'Добавлено в очередь',
        en: 'Added to queue',
      );
  String get clearQueue => _pick(
        uk: 'Очистити далі',
        ru: 'Очистить далее',
        en: 'Clear up next',
      );
  String get queueEmpty => _pick(
        uk: 'Черга відтворення порожня',
        ru: 'Очередь воспроизведения пуста',
        en: 'Play queue is empty',
      );
  String get upNextSection => _pick(
        uk: 'Далі у черзі',
        ru: 'Далее в очереди',
        en: 'Up next',
      );
  String get dragToReorderHint => _pick(
        uk: 'Утримуйте і перетягніть для зміни порядку',
        ru: 'Удерживайте и перетащите для изменения порядка',
        en: 'Drag to reorder tracks',
      );

  // Search & Variations
  String get searchMusicHint => _pick(
        uk: 'Назва пісні або виконавець (YouTube)...',
        ru: 'Название песни или исполнитель (YouTube)...',
        en: 'Search song title or artist (YouTube)...',
      );
  String get searchButton => _pick(uk: 'Знайти', ru: 'Найти', en: 'Search');
  String get searchingMusic => _pick(
        uk: 'Шукаємо треки та варіації...',
        ru: 'Ищем треки и вариации...',
        en: 'Searching tracks and variations...',
      );
  String get filterAllVariations => _pick(
        uk: 'Всі варіації',
        ru: 'Все вариации',
        en: 'All variations',
      );
  String get filterOriginal => _pick(
        uk: 'Оригінал',
        ru: 'Оригинал',
        en: 'Original',
      );
  String get filterSlowed => _pick(
        uk: 'Повільніше (Slowed)',
        ru: 'Медленнее (Slowed)',
        en: 'Slowed + Reverb',
      );
  String get filterSpedUp => _pick(
        uk: 'Швидше (Sped Up)',
        ru: 'Быстрее (Sped Up)',
        en: 'Sped Up / Nightcore',
      );
  String get playbackSpeedLabel => _pick(
        uk: 'Швидкість',
        ru: 'Скорость',
        en: 'Speed',
      );
  String get badgeOriginal => _pick(uk: 'Оригінал', ru: 'Оригинал', en: 'Original');
  String get badgeSlowed => _pick(uk: 'Повільніше', ru: 'Медленнее', en: 'Slowed');
  String get badgeSpedUp => _pick(uk: 'Швидше', ru: 'Быстрее', en: 'Sped Up');
  String get searchEmptyState => _pick(
        uk: 'Введіть назву пісні, щоб знайти оригінал і всі варіації (Remix, Hardtekk, Slowed, Sped Up).',
        ru: 'Введите название песни, чтобы найти оригинал и все вариации (Remix, Hardtekk, Slowed, Sped Up).',
        en: 'Type a song title to find the original and all variations (Remix, Hardtekk, Slowed, Sped Up).',
      );
  String get variationsForLibraryTitle => _pick(
        uk: 'Варіації та схоже до ваших треків',
        ru: 'Вариации и похожее на ваши треки',
        en: 'Variations & similar to your tracks',
      );
  String get supportedPlatformsHint => _pick(
        uk: 'Підтримуються: YouTube, SoundCloud, TikTok, Instagram та прямі аудіопосилання (.mp3, .m4a, .opus, .ogg).',
        ru: 'Поддерживаются: YouTube, SoundCloud, TikTok, Instagram и прямые аудиоссылки (.mp3, .m4a, .opus, .ogg).',
        en: 'Supported: YouTube, SoundCloud, TikTok, Instagram, and direct audio links (.mp3, .m4a, .opus, .ogg).',
      );

  // Player & errors
  String get nowPlaying => _pick(uk: 'Зараз грає', ru: 'Сейчас играет', en: 'Now playing');
  String get playingOffline => _pick(
        uk: 'Локальний файл (Офлайн)',
        ru: 'Локальный файл (Офлайн)',
        en: 'Local file (Offline)',
      );
  String get playingStream => _pick(
        uk: 'Буферизований стрім',
        ru: 'Буферизованный стрим',
        en: 'Buffered stream',
      );
  String get playbackError => _pick(
        uk: 'Помилка відтворення. Перевірте мережу або збережіть трек офлайн.',
        ru: 'Ошибка воспроизведения. Проверьте сеть или сохраните трек офлайн.',
        en: 'Playback error. Check connection or save track offline.',
      );
  String get shuffle => _pick(uk: 'Перемішати', ru: 'Перемешать', en: 'Shuffle');
  String get repeat => _pick(uk: 'Повтор', ru: 'Повтор', en: 'Repeat');
  String get unknownArtist => _pick(
        uk: 'Невідомий виконавець',
        ru: 'Неизвестный исполнитель',
        en: 'Unknown artist',
      );

  // Voice assistant & commands
  String get voiceSearchTooltip => _pick(
        uk: 'Голосовий пошук і команди',
        ru: 'Голосовой поиск и команды',
        en: 'Voice search & commands',
      );
  String get voiceListeningTitle => _pick(
        uk: 'Слухаю вас...',
        ru: 'Слушаю вас...',
        en: 'Listening...',
      );
  String get voiceProcessingTitle => _pick(
        uk: 'Розпізнаю трек...',
        ru: 'Распознаю трек...',
        en: 'Recognizing...',
      );
  String get voiceHint => _pick(
        uk: 'Скажіть назву пісні, «Включи ...» або наспівайте рядок із тексту',
        ru: 'Скажите название песни, «Включи ...» или напойте строчку из текста',
        en: 'Say a song name, "Play ...", or sing a line from the lyrics',
      );
  String get voiceBannerTitle => _pick(
        uk: 'Голосовий пошук музики',
        ru: 'Голосовой поиск музыки',
        en: 'Voice music search',
      );
  String get voiceBannerSubtitle => _pick(
        uk: 'Натисніть мікрофон — скажіть команду або наспівайте слова пісні',
        ru: 'Нажмите микрофон — скажите команду или напойте слова песни',
        en: 'Tap the mic to say a command or sing song lyrics',
      );
  String get voicePermissionError => _pick(
        uk: 'Потрібен дозвіл на мікрофон',
        ru: 'Нужно разрешение на микрофон',
        en: 'Microphone permission required',
      );
  String get voiceNoMatch => _pick(
        uk: 'Не вдалося розпізнати. Спробуйте сказати чіткіше.',
        ru: 'Не удалось распознать. Попробуйте сказать чётче.',
        en: 'Could not recognize speech. Please try again.',
      );
  String get voiceUnavailable => _pick(
        uk: 'Голосове розпізнавання недоступне на цьому пристрої',
        ru: 'Голосовое распознавание недоступно на этом устройстве',
        en: 'Voice recognition is unavailable on this device',
      );
  String get voicePaused => _pick(uk: 'Пауза', ru: 'Пауза', en: 'Paused');
  String get voiceResumed => _pick(
        uk: 'Відтворення продовжено',
        ru: 'Воспроизведение продолжено',
        en: 'Playback resumed',
      );
}
