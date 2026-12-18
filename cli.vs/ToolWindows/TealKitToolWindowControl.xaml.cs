using System;
using System.IO;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;
using Community.VisualStudio.Toolkit;
using Microsoft.VisualStudio.PlatformUI;
using Microsoft.VisualStudio.Shell;
using Microsoft.Web.WebView2.Core;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using TealKit.VisualStudio.Services;

namespace TealKit.VisualStudio.ToolWindows
{
    public partial class TealKitToolWindowControl : UserControl, IDisposable
    {
        private readonly VsIdeBridge _ide = new VsIdeBridge();
        private readonly AgentBackendManager _agent;
        private readonly YamlConfigService _yaml = new YamlConfigService();
        private WebViewMessageRouter? _router;
        private bool _initialized;

        public static TealKitToolWindowControl? ActiveInstance { get; private set; }

        public TealKitToolWindowControl()
        {
            InitializeComponent();
            _agent = new AgentBackendManager(_ide);
            ActiveInstance = this;
            Loaded += OnLoaded;
            VSColorTheme.ThemeChanged += OnVsThemeChanged;
        }

        private void OnLoaded(object sender, RoutedEventArgs e)
        {
            if (_initialized) return;
            _initialized = true;
            _ = InitializeAsync();
        }

        private async Task InitializeAsync()
        {
            try
            {
                var userDataDir = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "TealKit",
                    "VisualStudioWebView2");
                Directory.CreateDirectory(userDataDir);

                var env = await CoreWebView2Environment.CreateAsync(null, userDataDir);
                await WebView.EnsureCoreWebView2Async(env);

                var extDir = Path.GetDirectoryName(typeof(TealKitToolWindowControl).Assembly.Location)
                    ?? AppDomain.CurrentDomain.BaseDirectory;
                var webviewDir = Path.Combine(extDir, "Resources", "webview");
                if (!Directory.Exists(webviewDir))
                {
                    StatusText.Text = $"WebView assets missing at {webviewDir}. Run cli.vs\\scripts\\prepare-bundle.ps1.";
                    return;
                }

                WebView.CoreWebView2.SetVirtualHostNameToFolderMapping(
                    "tealkit.local",
                    webviewDir,
                    CoreWebView2HostResourceAccessKind.Allow);

                _router = new WebViewMessageRouter(_agent, _ide, _yaml, PostToWebView);
                WebView.CoreWebView2.WebMessageReceived += OnWebMessageReceived;
                WebView.CoreWebView2.NavigationCompleted += (s, args) =>
                {
                    LoadingOverlay.Visibility = Visibility.Collapsed;
                    ApplyCurrentVsTheme();
                };

                WebView.CoreWebView2.Navigate("https://tealkit.local/index.html");

                var workspace = await _ide.GetWorkspaceDirectoryAsync();
                _agent.Start(workspace);
            }
            catch (Exception ex)
            {
                StatusText.Text = $"WebView2 init failed: {ex.Message}";
            }
        }

        private void OnWebMessageReceived(object? sender, CoreWebView2WebMessageReceivedEventArgs e)
        {
            var router = _router;
            if (router == null) return;
            try
            {
                var json = e.WebMessageAsJson;
                if (string.IsNullOrWhiteSpace(json)) return;
                var obj = JObject.Parse(json);
                Dispatcher.BeginInvoke(DispatcherPriority.Normal, new Action(() =>
                {
                    ThreadHelper.JoinableTaskFactory.RunAsync(async () =>
                    {
                        try
                        {
                            await router.HandleWebViewMessageAsync(obj);
                        }
                        catch (Exception ex)
                        {
                            System.Diagnostics.Debug.WriteLine($"[TealKit] WebView message error: {ex}");
                        }
                    }).FireAndForget();
                }));
            }
            catch
            {
                // Ignore malformed webview messages
            }
        }

        public void PostToWebView(object payload)
        {
            ThreadHelper.JoinableTaskFactory.RunAsync(async () =>
            {
                await ThreadHelper.JoinableTaskFactory.SwitchToMainThreadAsync();
                try
                {
                    if (WebView?.CoreWebView2 == null) return;
                    var json = JsonConvert.SerializeObject(payload, Formatting.None);
                    WebView.CoreWebView2.PostWebMessageAsJson(json);
                }
                catch
                {
                    // Ignore when window is closing
                }
            }).FireAndForget();
        }

        public void InjectSelectionPrompt(string filePath, string selectedText)
        {
            var rel = filePath;
            if (!string.IsNullOrEmpty(_agent.WorkspaceDir) &&
                filePath.StartsWith(_agent.WorkspaceDir, StringComparison.OrdinalIgnoreCase))
            {
                rel = filePath.Substring(_agent.WorkspaceDir.Length).TrimStart('\\', '/');
            }
            PostToWebView(new
            {
                type = "insert_context",
                filePath = rel,
                selection = selectedText
            });
        }

        private void OnVsThemeChanged(ThemeChangedEventArgs e) => ApplyCurrentVsTheme();

        private void ApplyCurrentVsTheme()
        {
            try
            {
                var bg = VSColorTheme.GetThemedColor(EnvironmentColors.ToolWindowBackgroundColorKey);
                var luminance = (0.299 * bg.R + 0.587 * bg.G + 0.114 * bg.B) / 255.0;
                PostToWebView(new { type = "set_vs_theme", theme = luminance > 0.5 ? "light" : "dark" });
            }
            catch
            {
                PostToWebView(new { type = "set_vs_theme", theme = "dark" });
            }
        }

        public void Dispose()
        {
            VSColorTheme.ThemeChanged -= OnVsThemeChanged;
            _agent.Dispose();
            try { WebView?.Dispose(); } catch { }
            if (ActiveInstance == this) ActiveInstance = null;
        }
    }
}
