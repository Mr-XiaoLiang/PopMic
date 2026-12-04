(() => {
  'use strict';

  const TRANSLATIONS = {
    zh: {
      'meta.title': 'Pop Mic — 把蓝牙遥控器变成 Mac 的语音输入设备',
      'meta.description': 'Pop Mic 是一个极小的 macOS 菜单栏工具，把小米蓝牙语音遥控器变成 Mac 的语音输入设备。',
      'a11y.skip': '跳到主要内容',
      'nav.features': '功能',
      'nav.how': '工作方式',
      'nav.requirements': '使用前提',
      'nav.language': '切换语言',
      'nav.github': 'GitHub 仓库',
      'hero.eyebrow': 'macOS 菜单栏工具 · GPL-3.0',
      'hero.title': '把蓝牙遥控器，变成 Mac 的语音输入设备',
      'hero.lede': '按住小米 RC003-MS / RC001-MS 遥控器的语音键，声音经蓝牙送入虚拟声卡，由输入法的语音转文字功能完成听写。Pop Mic 只做这一件事，常驻菜单栏，不干扰其他操作。',
      'hero.secondary': '了解功能',
      'hero.cta_note': '适用于 macOS 14 及以上 · 免费开源',
      'download.button': '下载最新版本',
      'download.button_version': '下载 {version}',
      'download.open_release': '前往发布页',
      'download.latest': '最新版本',
      'download.checking': '正在获取版本信息…',
      'download.detail': '{size} · 发布于 {date}',
      'download.fallback': '暂时无法获取版本信息，仍可直接下载最新安装包。',
      'download.no_asset': '当前版本未附带 PKG 安装包，请前往发布页。',
      'download.all_releases': '查看全部版本',
      'metrics.eyebrow': '资源占用',
      'metrics.title': '极小的体积与占用',
      'metrics.lede': '原生 Swift 构建，不含浏览器运行时，不引入额外的守护进程。',
      'metrics.installer.title': '安装包体积',
      'metrics.installer.desc': 'PKG 安装包约 {installer} MB。',
      'metrics.disk.title': '安装后磁盘占用',
      'metrics.disk.desc': '安装到「应用程序」后约 {disk} MB。',
      'metrics.memory.title': '运行内存占用',
      'metrics.memory.desc': '内存占用最低约 {memory} MB（实测）',
      'features.eyebrow': '功能',
      'features.title': '精简而完整',
      'features.lede': '按键与音频是两条独立通道，各司其职。',
      'feature.voice.title': '语音键即按即说',
      'feature.voice.desc': '语音键映射为 Fn，直接触发输入法的语音听写。',
      'feature.mapping.title': '按键映射',
      'feature.mapping.desc': '每个遥控器按键都可录制并映射为标准键盘键。',
      'feature.disc.title': '快捷圆盘',
      'feature.disc.desc': '四个方向与中心键分别绑定启动应用、快捷键、系统操作或网址。',
      'feature.native.title': '原生菜单栏工具',
      'feature.native.desc': 'Swift 与 AppKit 构建，常驻菜单栏，支持开机自动启动。',
      'feature.audio.title': '按需启停音频',
      'feature.audio.desc': '语音开始时启动音频引擎，空闲三秒后释放，闲置不占用输出单元。',
      'feature.hid.title': '不干扰系统',
      'feature.hid.desc': '非独占 HID 监听，保留音量键等系统原生行为。',
      'how.eyebrow': '工作方式',
      'how.title': '两条独立通道',
      'how.key.title': '按键通道',
      'how.key.body': '语音键（F5）经映射成为 Fn，输入法开始听写；其余按键按配置转换为标准键盘键。',
      'how.audio.title': '音频通道',
      'how.audio.body': '遥控器麦克风通过 BLE ATVV 送出 ADPCM 音频，解码为 PCM 后写入虚拟声卡，供输入法收音。',
      'requirements.title': '使用前提',
      'requirements.body': '需要 macOS 14 或更高版本、小米 RC003-MS / RC001-MS 遥控器，以及支持 Fn 触发与自定义麦克风的输入法。',
      'requirements.readme': '虚拟声卡配置见仓库 README',
      'driver.eyebrow': '独立组件',
      'driver.title': '虚拟声卡驱动',
      'driver.body': '语音输入需要虚拟声卡把遥控器采集的声音送入输入法。该驱动是独立安装包，不随 App 版本更新，只需安装一次。',
      'driver.note': '安装需要管理员权限；完成后重新打开输入法，并把语音麦克风选为 MiRemoteV 2ch。',
      'driver.button': '下载虚拟声卡驱动',
      'footer.tagline': '把蓝牙遥控器作为 Mac 的语音输入设备。',
      'footer.github': 'GitHub 仓库',
      'footer.origin': '派生自 HD838A/remote-mic-app',
      'footer.license': '以 GPL-3.0-only 开源'
    },
    en: {
      'meta.title': 'Pop Mic — Turn a Bluetooth remote into a Mac dictation device',
      'meta.description': 'Pop Mic is a remarkably small macOS menu bar utility that turns a Xiaomi Bluetooth voice remote into a Mac dictation device.',
      'a11y.skip': 'Skip to main content',
      'nav.features': 'Features',
      'nav.how': 'How it works',
      'nav.requirements': 'Requirements',
      'nav.language': 'Switch language',
      'nav.github': 'GitHub repository',
      'hero.eyebrow': 'macOS menu bar utility · GPL-3.0',
      'hero.title': 'Turn a Bluetooth remote into a Mac dictation device',
      'hero.lede': 'Hold the voice key on a Xiaomi RC003-MS or RC001-MS remote. Audio travels over Bluetooth into a virtual audio device, and your input method turns it into text. Pop Mic does only this, lives in the menu bar, and stays out of the way.',
      'hero.secondary': 'Explore features',
      'hero.cta_note': 'Requires macOS 14 or later · Free and open source',
      'download.button': 'Download latest',
      'download.button_version': 'Download {version}',
      'download.open_release': 'Open release page',
      'download.latest': 'Latest release',
      'download.checking': 'Fetching release information…',
      'download.detail': '{size} · Published {date}',
      'download.fallback': 'Release information is unavailable; the latest installer can still be downloaded.',
      'download.no_asset': 'This release has no PKG installer. Open the release page.',
      'download.all_releases': 'All releases',
      'metrics.eyebrow': 'Footprint',
      'metrics.title': 'A remarkably small footprint',
      'metrics.lede': 'Built natively in Swift, with no browser runtime and no extra daemon.',
      'metrics.installer.title': 'Installer size',
      'metrics.installer.desc': 'The PKG installer is about {installer} MB.',
      'metrics.disk.title': 'Disk usage after install',
      'metrics.disk.desc': 'About {disk} MB once installed in Applications.',
      'metrics.memory.title': 'Runtime memory',
      'metrics.memory.desc': 'Memory usage as low as about {memory} MB (measured)',
      'features.eyebrow': 'Features',
      'features.title': 'Deliberately focused',
      'features.lede': 'Keys and audio travel through two independent paths.',
      'feature.voice.title': 'Push-to-talk voice key',
      'feature.voice.desc': 'The voice key maps to Fn to start dictation in your input method.',
      'feature.mapping.title': 'Key remapping',
      'feature.mapping.desc': 'Every remote button can be recorded and mapped to a standard keyboard key.',
      'feature.disc.title': 'Quick action disc',
      'feature.disc.desc': 'Four directions and the centre key launch apps, send shortcuts, run system actions or open URLs.',
      'feature.native.title': 'Native menu bar utility',
      'feature.native.desc': 'Built with Swift and AppKit, living in the menu bar with optional launch at login.',
      'feature.audio.title': 'Audio on demand',
      'feature.audio.desc': 'The audio engine starts when voice begins and is released after three idle seconds.',
      'feature.hid.title': 'Non-intrusive HID',
      'feature.hid.desc': 'Non-exclusive monitoring preserves native behaviour such as the volume keys.',
      'how.eyebrow': 'How it works',
      'how.title': 'Two independent paths',
      'how.key.title': 'Key path',
      'how.key.body': 'The voice key (F5) is mapped to Fn so dictation begins; other buttons are converted to standard keyboard keys as configured.',
      'how.audio.title': 'Audio path',
      'how.audio.body': 'The remote microphone sends ADPCM audio over BLE ATVV. It is decoded to PCM, written to a virtual audio device, and received by the input method.',
      'requirements.title': 'Before you start',
      'requirements.body': 'Requires macOS 14 or later, a Xiaomi RC003-MS or RC001-MS remote, and an input method that supports Fn-triggered dictation with a selectable microphone.',
      'requirements.readme': 'See the repository README for virtual audio device setup',
      'driver.eyebrow': 'Standalone component',
      'driver.title': 'Virtual audio driver',
      'driver.body': 'Voice input needs a virtual audio device to pass the remote microphone to the input method. This standalone installer does not change with app versions and only needs to be installed once.',
      'driver.note': 'Installation requires administrator privileges. Reopen the input method afterward and select MiRemoteV 2ch as its microphone.',
      'driver.button': 'Download virtual audio driver',
      'footer.tagline': 'A Bluetooth remote as a Mac dictation device.',
      'footer.github': 'GitHub repository',
      'footer.origin': 'Derived from HD838A/remote-mic-app',
      'footer.license': 'Open source under GPL-3.0-only'
    }
  };

  const LATEST_API = 'https://api.github.com/repos/Mr-XiaoLiang/PopMic/releases/latest';
  const RELEASES_URL = 'https://github.com/Mr-XiaoLiang/PopMic/releases';
  const FALLBACK_URL = 'https://github.com/Mr-XiaoLiang/PopMic/releases/latest/download/PopMic.pkg';
  const LANGUAGE_KEY = 'popmic.language';
  const RELEASE_CACHE_KEY = 'popmic.release.v1';
  const METRICS_URL = './metrics.json';
  const CACHE_TTL = 10 * 60 * 1000;

  let language = 'zh';
  let releaseState = 'loading';
  let release = null;
  let metrics = null;

  function t(key, values) {
    const table = TRANSLATIONS[language] || TRANSLATIONS.zh;
    const template = table[key] || TRANSLATIONS.zh[key] || key;
    if (!values) return template;
    return template.replace(/\{(\w+)\}/g, (match, name) =>
      Object.prototype.hasOwnProperty.call(values, name) ? String(values[name]) : match);
  }

  function detectLanguage() {
    try {
      const saved = localStorage.getItem(LANGUAGE_KEY);
      if (saved === 'zh' || saved === 'en') return saved;
    } catch (_) { /* storage may be unavailable */ }
    return (navigator.language || '').toLowerCase().startsWith('zh') ? 'zh' : 'en';
  }

  // The three footprint values live only in website/metrics.json. Before the
  // file loads, placeholders keep the layout intact.
  function metricValues() {
    return {
      installer: metrics ? String(metrics.installerMB) : '—',
      disk: metrics ? String(metrics.diskMB) : '—',
      memory: metrics ? String(metrics.memoryMB) : '—'
    };
  }

  function renderMetrics() {
    const values = metricValues();
    document.querySelectorAll('[data-metric-value]').forEach((element) => {
      const unit = element.querySelector('.unit');
      const value = values[element.dataset.metricValue] || '—';
      element.textContent = value + ' ';
      if (unit) element.appendChild(unit);
    });
  }

  function formatSize(bytes) {
    if (typeof bytes !== 'number' || bytes <= 0) return '';
    return (bytes / (1024 * 1024)).toFixed(1) + ' MB';
  }

  function formatDate(iso) {
    if (!iso) return '';
    const date = new Date(iso);
    if (Number.isNaN(date.getTime())) return '';
    return new Intl.DateTimeFormat(language === 'zh' ? 'zh-CN' : 'en-US', {
      year: 'numeric', month: language === 'zh' ? 'long' : 'short', day: 'numeric'
    }).format(date);
  }

  function renderRelease() {
    const button = document.getElementById('download-button');
    const label = document.getElementById('download-label');
    const version = document.getElementById('release-version');
    const detail = document.getElementById('release-detail');
    const link = document.getElementById('release-link');
    if (!button || !label || !version || !detail || !link) return;

    if (releaseState === 'ready' && release) {
      button.href = release.url;
      label.textContent = t('download.button_version', { version: release.version });
      version.textContent = release.version;
      const size = formatSize(release.size);
      const date = formatDate(release.date);
      detail.textContent = t('download.detail', { size: size || '—', date: date || '—' });
      link.href = release.pageUrl;
    } else if (releaseState === 'noAsset' && release) {
      button.href = release.pageUrl;
      label.textContent = t('download.open_release');
      version.textContent = release.version;
      detail.textContent = t('download.no_asset');
      link.href = release.pageUrl;
    } else {
      button.href = FALLBACK_URL;
      label.textContent = t('download.button');
      version.textContent = '—';
      detail.textContent = releaseState === 'loading'
        ? t('download.checking')
        : t('download.fallback');
      link.href = RELEASES_URL;
    }
  }

  function applyLanguage(next) {
    language = next === 'en' ? 'en' : 'zh';
    document.documentElement.lang = language === 'zh' ? 'zh-CN' : 'en';
    document.documentElement.dataset.lang = language;
    try { localStorage.setItem(LANGUAGE_KEY, language); } catch (_) { /* ignore */ }

    const values = metricValues();
    document.querySelectorAll('[data-i18n]').forEach((element) => {
      element.textContent = t(element.dataset.i18n, values);
    });
    document.querySelectorAll('[data-i18n-aria]').forEach((element) => {
      element.setAttribute('aria-label', t(element.dataset.i18nAria, values));
    });
    document.querySelectorAll('[data-i18n-content]').forEach((element) => {
      element.setAttribute('content', t(element.dataset.i18nContent, values));
    });
    document.querySelectorAll('[data-lang-option]').forEach((button) => {
      const active = button.dataset.langOption === language;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', String(active));
    });

    document.title = t('meta.title', values);
    renderMetrics();
    renderRelease();
  }

  function readCache() {
    try {
      const raw = sessionStorage.getItem(RELEASE_CACHE_KEY);
      if (!raw) return null;
      const cached = JSON.parse(raw);
      if (!cached || Date.now() - cached.timestamp > CACHE_TTL) return null;
      return cached.release || null;
    } catch (_) { return null; }
  }

  function writeCache(value) {
    try {
      sessionStorage.setItem(RELEASE_CACHE_KEY, JSON.stringify({ timestamp: Date.now(), release: value }));
    } catch (_) { /* ignore */ }
  }

  async function loadRelease() {
    const cached = readCache();
    if (cached) {
      release = cached;
      releaseState = cached.hasAsset ? 'ready' : 'noAsset';
      renderRelease();
      return;
    }

    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(), 8000);
    try {
      // A timestamp query avoids stale CDN responses for the /latest endpoint.
      const response = await fetch(LATEST_API + '?t=' + Date.now(), { signal: controller.signal });
      if (!response.ok) throw new Error('HTTP ' + response.status);
      const data = await response.json();
      // The download button always points at the first PKG of the latest release.
      const assets = Array.isArray(data.assets) ? data.assets : [];
      const pkg = assets.find((asset) =>
        typeof asset.name === 'string' && asset.name.toLowerCase().endsWith('.pkg'));
      const hasAsset = Boolean(pkg && typeof pkg.browser_download_url === 'string');
      release = {
        version: typeof data.tag_name === 'string' ? data.tag_name : '—',
        size: pkg && typeof pkg.size === 'number' ? pkg.size : null,
        date: typeof data.published_at === 'string' ? data.published_at : null,
        url: hasAsset ? pkg.browser_download_url : (data.html_url || RELEASES_URL),
        pageUrl: typeof data.html_url === 'string' ? data.html_url : RELEASES_URL,
        hasAsset
      };
      releaseState = hasAsset ? 'ready' : 'noAsset';
      writeCache(release);
    } catch (_) {
      release = null;
      releaseState = 'error';
    } finally {
      clearTimeout(timeout);
    }
    renderRelease();
  }

  async function loadMetrics() {
    try {
      // A timestamp query prevents a cached config from hiding a new deploy.
      const response = await fetch(METRICS_URL + '?t=' + Date.now(), { cache: 'no-store' });
      if (!response.ok) throw new Error('HTTP ' + response.status);
      const data = await response.json();
      const keys = ['installerMB', 'diskMB', 'memoryMB'];
      if (!keys.every((key) => typeof data[key] === 'number' && data[key] > 0)) {
        throw new Error('invalid metrics configuration');
      }
      metrics = data;
    } catch (error) {
      console.warn('Pop Mic: site metrics are unavailable.', error);
    }
    applyLanguage(language);
  }

  document.querySelectorAll('[data-lang-option]').forEach((button) => {
    button.addEventListener('click', () => applyLanguage(button.dataset.langOption));
  });

  applyLanguage(detectLanguage());
  loadRelease();
  loadMetrics();
})();
