using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using Community.VisualStudio.Toolkit;
using Microsoft.VisualStudio;
using Microsoft.VisualStudio.Shell;
using Microsoft.VisualStudio.Shell.Interop;
using Microsoft.VisualStudio.Text;

namespace TealKit.VisualStudio.Services
{
    /// <summary>
    /// Bridges Visual Studio IDE operations (solution folder, editor selection,
    /// file opening, native side-by-side diff, clipboard, and file picker).
    /// </summary>
    public sealed class VsIdeBridge
    {
        public async Task<string> GetWorkspaceDirectoryAsync()
        {
            await ThreadHelper.JoinableTaskFactory.SwitchToMainThreadAsync();
            try
            {
                var solution = await VS.Solutions.GetCurrentSolutionAsync();
                if (solution != null && !string.IsNullOrWhiteSpace(solution.FullPath))
                {
                    var dir = Directory.Exists(solution.FullPath)
                        ? solution.FullPath
                        : Path.GetDirectoryName(solution.FullPath);
                    if (!string.IsNullOrWhiteSpace(dir) && Directory.Exists(dir))
                    {
                        return dir!;
                    }
                }
            }
            catch
            {
                // Fallback below
            }

            return Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        }

        public async Task<(string? FilePath, string? SelectedText)> GetActiveSelectionAsync()
        {
            await ThreadHelper.JoinableTaskFactory.SwitchToMainThreadAsync();
            try
            {
                var docView = await VS.Documents.GetActiveDocumentViewAsync();
                if (docView?.TextView == null) return (null, null);

                var filePath = docView.FilePath;
                var selection = docView.TextView.Selection;
                var selectedText = selection.IsEmpty
                    ? null
                    : selection.SelectedSpans.FirstOrDefault().GetText();

                return (filePath, selectedText);
            }
            catch
            {
                return (null, null);
            }
        }

        public async Task OpenFileAsync(string filePath, int? line = null, bool createIfMissing = false)
        {
            if (string.IsNullOrWhiteSpace(filePath)) return;
            await ThreadHelper.JoinableTaskFactory.SwitchToMainThreadAsync();
            try
            {
                if (Directory.Exists(filePath))
                {
                    System.Diagnostics.Process.Start("explorer.exe", $"\"{filePath}\"");
                    return;
                }
                if (!File.Exists(filePath))
                {
                    if (!createIfMissing) return;
                    var dir = Path.GetDirectoryName(filePath);
                    if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                    File.WriteAllText(filePath, string.Empty);
                }

                DocumentView? docView = null;
                var opened = false;

                try
                {
                    docView = await VS.Documents.OpenAsync(filePath);
                    opened = docView != null;
                }
                catch
                {
                    // Try VsShellUtilities fallback below
                }

                if (!opened)
                {
                    try
                    {
                        VsShellUtilities.OpenDocument(
                            ServiceProvider.GlobalProvider,
                            filePath,
                            VSConstants.LOGVIEWID.TextView_guid,
                            out _,
                            out _,
                            out IVsWindowFrame frame);
                        if (frame != null)
                        {
                            ErrorHandler.ThrowOnFailure(frame.Show());
                            opened = true;
                        }
                        docView = await VS.Documents.GetDocumentViewAsync(filePath);
                    }
                    catch
                    {
                        // Try explicit text editor fallback below
                    }
                }

                if (!opened)
                {
                    try
                    {
                        VsShellUtilities.OpenDocumentWithSpecificEditor(
                            ServiceProvider.GlobalProvider,
                            filePath,
                            VSConstants.VsEditorFactoryGuid.TextEditor_guid,
                            VSConstants.LOGVIEWID.TextView_guid,
                            out _,
                            out _,
                            out IVsWindowFrame editorFrame);
                        if (editorFrame != null)
                        {
                            ErrorHandler.ThrowOnFailure(editorFrame.Show());
                            opened = true;
                        }
                        docView = await VS.Documents.GetDocumentViewAsync(filePath);
                    }
                    catch
                    {
                        // Fallback to OS shell below
                    }
                }

                if (!opened)
                {
                    System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(filePath)
                    {
                        UseShellExecute = true
                    });
                }

                if (docView?.TextView != null && line.HasValue && line.Value > 0)
                {
                    var snapshot = docView.TextView.TextSnapshot;
                    var lineIdx = Math.Min(Math.Max(0, line.Value - 1), Math.Max(0, snapshot.LineCount - 1));
                    var snapshotLine = snapshot.GetLineFromLineNumber(lineIdx);
                    docView.TextView.Caret.MoveTo(snapshotLine.Start);
                    docView.TextView.ViewScroller.EnsureSpanVisible(new SnapshotSpan(snapshotLine.Start, 0));
                }
            }
            catch
            {
                // Ignore open errors
            }
        }

        public async Task OpenDiffAsync(string originalPath, string proposedContent, string title)
        {
            await ThreadHelper.JoinableTaskFactory.SwitchToMainThreadAsync();
            try
            {
                var tempDir = Path.Combine(Path.GetTempPath(), "tealkit_vs_diffs");
                Directory.CreateDirectory(tempDir);
                var ext = Path.GetExtension(originalPath);
                var rightPath = Path.Combine(tempDir, $"proposed_{Guid.NewGuid():N}{ext}");
                File.WriteAllText(rightPath, proposedContent ?? string.Empty);

                var leftPath = File.Exists(originalPath)
                    ? originalPath
                    : Path.Combine(tempDir, $"empty_{Guid.NewGuid():N}{ext}");
                if (!File.Exists(leftPath))
                {
                    File.WriteAllText(leftPath, string.Empty);
                }

                var diffService = await VS.GetServiceAsync<SVsDifferenceService, IVsDifferenceService>();
                diffService?.OpenComparisonWindow2(
                    leftPath,
                    rightPath,
                    title,
                    "TealKit Proposed Change",
                    Path.GetFileName(originalPath) + " (Current)",
                    Path.GetFileName(originalPath) + " (Proposed)",
                    string.Empty,
                    string.Empty,
                    0);
            }
            catch
            {
                await OpenFileAsync(originalPath);
            }
        }

        public async Task<string?> ExportMarkdownAsync(string content, string? initialDir = null)
        {
            await ThreadHelper.JoinableTaskFactory.SwitchToMainThreadAsync();
            var dialog = new Microsoft.Win32.SaveFileDialog
            {
                Title = "Export TealKit Response",
                FileName = $"tealkit_response_{DateTime.Now:yyyyMMdd_HHmmss}.md",
                InitialDirectory = !string.IsNullOrWhiteSpace(initialDir) && Directory.Exists(initialDir)
                    ? initialDir
                    : Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
                Filter = "Markdown (*.md)|*.md|All Files (*.*)|*.*"
            };
            if (dialog.ShowDialog() == true)
            {
                File.WriteAllText(dialog.FileName, content ?? string.Empty);
                await OpenFileAsync(dialog.FileName);
                return dialog.FileName;
            }
            return null;
        }

        public async Task<List<string>> PickFilesAsync()
        {
            await ThreadHelper.JoinableTaskFactory.SwitchToMainThreadAsync();
            var result = new List<string>();
            var dialog = new Microsoft.Win32.OpenFileDialog
            {
                Title = "Attach files to TealKit",
                Multiselect = true,
                Filter = "All Files (*.*)|*.*"
            };
            if (dialog.ShowDialog() == true)
            {
                result.AddRange(dialog.FileNames);
            }
            return result;
        }

        public async Task<string?> GetClipboardTextAsync()
        {
            await ThreadHelper.JoinableTaskFactory.SwitchToMainThreadAsync();
            try
            {
                return Clipboard.ContainsText() ? Clipboard.GetText() : null;
            }
            catch
            {
                return null;
            }
        }

        public List<object> SearchWorkspaceFiles(string workspaceDir, string query, int maxResults = 30)
        {
            var results = new List<object>();
            if (string.IsNullOrWhiteSpace(workspaceDir) || !Directory.Exists(workspaceDir))
            {
                return results;
            }

            var ignoredDirs = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
            {
                ".git", ".vs", "bin", "obj", "node_modules", ".dart_tool", "build", ".venv", "packages", ".tealkit"
            };
            var imageExts = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
            {
                ".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp"
            };

            var q = (query ?? string.Empty).Trim().ToLowerInvariant();
            var stack = new Stack<string>();
            stack.Push(workspaceDir);

            while (stack.Count > 0 && results.Count < maxResults)
            {
                var dir = stack.Pop();
                try
                {
                    foreach (var file in Directory.EnumerateFiles(dir))
                    {
                        var rel = file.Substring(workspaceDir.Length).TrimStart('\\', '/').Replace('\\', '/');
                        if (string.IsNullOrEmpty(q) || rel.ToLowerInvariant().Contains(q))
                        {
                            var ext = Path.GetExtension(file);
                            results.Add(new
                            {
                                name = Path.GetFileName(file),
                                path = file,
                                relativePath = rel,
                                isImage = imageExts.Contains(ext)
                            });
                            if (results.Count >= maxResults) break;
                        }
                    }

                    foreach (var sub in Directory.EnumerateDirectories(dir))
                    {
                        var name = Path.GetFileName(sub);
                        if (!ignoredDirs.Contains(name))
                        {
                            stack.Push(sub);
                        }
                    }
                }
                catch
                {
                    // Skip inaccessible folders
                }
            }

            return results;
        }
    }
}
