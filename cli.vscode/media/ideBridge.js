// Shared IDE bridge shim:
// - In VS Code: acquireVsCodeApi() already exists (no-op).
// - In Visual Studio (WebView2): polyfills acquireVsCodeApi() over window.chrome.webview
//   and provides Visual Studio theme CSS variables (--vscode-*).
(function () {
  if (typeof window.acquireVsCodeApi === 'function') {
    return;
  }

  const STATE_KEY = 'tealkit_vs_webview_state_v1';

  const DARK_THEME_VARS = {
    '--vscode-font-family': '"Segoe UI", -apple-system, BlinkMacSystemFont, Roboto, Helvetica, Arial, sans-serif',
    '--vscode-font-size': '13px',
    '--vscode-editor-font-family': 'Cascadia Code, Consolas, "Courier New", monospace',
    '--vscode-foreground': '#e2e8f0',
    '--vscode-descriptionForeground': '#94a3b8',
    '--vscode-sideBar-background': '#1e1e1e',
    '--vscode-editor-background': '#181818',
    '--vscode-sideBarSectionHeader-border': '#333333',
    '--vscode-panel-border': '#333333',
    '--vscode-widget-border': '#3c3c3c',
    '--vscode-input-background': '#252526',
    '--vscode-input-foreground': '#e2e8f0',
    '--vscode-input-border': '#3c3c3c',
    '--vscode-input-placeholderForeground': '#7a8899',
    '--vscode-dropdown-background': '#252526',
    '--vscode-dropdown-foreground': '#e2e8f0',
    '--vscode-dropdown-border': '#3c3c3c',
    '--vscode-button-background': '#0d9488',
    '--vscode-button-foreground': '#ffffff',
    '--vscode-button-hoverBackground': '#0f766e',
    '--vscode-button-secondaryBackground': '#2d2d30',
    '--vscode-button-secondaryForeground': '#e2e8f0',
    '--vscode-button-secondaryHoverBackground': '#3e3e42',
    '--vscode-focusBorder': '#14b8a6',
    '--vscode-list-hoverBackground': '#2a2d2e',
    '--vscode-list-activeSelectionBackground': '#094771',
    '--vscode-textCodeBlock-background': '#141414',
    '--vscode-textLink-foreground': '#38bdf8',
    '--vscode-errorForeground': '#f87171',
    '--vscode-editorWarning-foreground': '#fbbf24',
    '--vscode-badge-background': '#0f766e',
    '--vscode-badge-foreground': '#ffffff',
    '--vscode-scrollbarSlider-background': 'rgba(121, 121, 121, 0.4)',
    '--vscode-scrollbarSlider-hoverBackground': 'rgba(100, 100, 100, 0.7)'
  };

  const LIGHT_THEME_VARS = {
    '--vscode-font-family': '"Segoe UI", -apple-system, BlinkMacSystemFont, Roboto, Helvetica, Arial, sans-serif',
    '--vscode-font-size': '13px',
    '--vscode-editor-font-family': 'Cascadia Code, Consolas, "Courier New", monospace',
    '--vscode-foreground': '#1e293b',
    '--vscode-descriptionForeground': '#64748b',
    '--vscode-sideBar-background': '#f3f4f6',
    '--vscode-editor-background': '#ffffff',
    '--vscode-sideBarSectionHeader-border': '#d1d5db',
    '--vscode-panel-border': '#d1d5db',
    '--vscode-widget-border': '#cbd5e1',
    '--vscode-input-background': '#ffffff',
    '--vscode-input-foreground': '#1e293b',
    '--vscode-input-border': '#cbd5e1',
    '--vscode-input-placeholderForeground': '#94a3b8',
    '--vscode-dropdown-background': '#ffffff',
    '--vscode-dropdown-foreground': '#1e293b',
    '--vscode-dropdown-border': '#cbd5e1',
    '--vscode-button-background': '#0d9488',
    '--vscode-button-foreground': '#ffffff',
    '--vscode-button-hoverBackground': '#0f766e',
    '--vscode-button-secondaryBackground': '#e2e8f0',
    '--vscode-button-secondaryForeground': '#1e293b',
    '--vscode-button-secondaryHoverBackground': '#cbd5e1',
    '--vscode-focusBorder': '#0d9488',
    '--vscode-list-hoverBackground': '#e5e7eb',
    '--vscode-list-activeSelectionBackground': '#dbeafe',
    '--vscode-textCodeBlock-background': '#f1f5f9',
    '--vscode-textLink-foreground': '#0284c7',
    '--vscode-errorForeground': '#dc2626',
    '--vscode-editorWarning-foreground': '#d97706',
    '--vscode-badge-background': '#0d9488',
    '--vscode-badge-foreground': '#ffffff',
    '--vscode-scrollbarSlider-background': 'rgba(100, 116, 139, 0.35)',
    '--vscode-scrollbarSlider-hoverBackground': 'rgba(100, 116, 139, 0.6)'
  };

  function applyTheme(theme) {
    const vars = theme === 'light' ? LIGHT_THEME_VARS : DARK_THEME_VARS;
    const root = document.documentElement;
    for (const [k, v] of Object.entries(vars)) {
      root.style.setProperty(k, v);
    }
  }

  applyTheme('dark');

  if (window.chrome && window.chrome.webview) {
    window.chrome.webview.addEventListener('message', function (ev) {
      let data = ev.data;
      if (typeof data === 'string') {
        try {
          data = JSON.parse(data);
        } catch (_) {}
      }
      if (data && data.type === 'set_vs_theme') {
        applyTheme(data.theme);
        return;
      }
      window.dispatchEvent(new MessageEvent('message', { data }));
    });
  }

  let apiInstance = null;
  window.acquireVsCodeApi = function () {
    if (apiInstance) return apiInstance;
    apiInstance = {
      postMessage: function (message) {
        if (window.chrome && window.chrome.webview) {
          window.chrome.webview.postMessage(message);
        }
      },
      getState: function () {
        try {
          const raw = window.localStorage.getItem(STATE_KEY);
          return raw ? JSON.parse(raw) : undefined;
        } catch (_) {
          return undefined;
        }
      },
      setState: function (state) {
        try {
          window.localStorage.setItem(STATE_KEY, JSON.stringify(state));
        } catch (_) {}
        return state;
      }
    };
    return apiInstance;
  };
})();
