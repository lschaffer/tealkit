using System.Threading.Tasks;
using Community.VisualStudio.Toolkit;
using Microsoft.VisualStudio.Shell;
using TealKit.VisualStudio.Services;
using TealKit.VisualStudio.ToolWindows;

namespace TealKit.VisualStudio.Commands
{
    [Command(PackageGuids.CommandSetGuidString, PackageGuids.AskSelectionCommandId)]
    internal sealed class AskTealKitSelectionCommand : BaseCommand<AskTealKitSelectionCommand>
    {
        protected override async Task ExecuteAsync(OleMenuCmdEventArgs e)
        {
            var bridge = new VsIdeBridge();
            var (filePath, selectedText) = await bridge.GetActiveSelectionAsync();
            await TealKitToolWindow.ShowAsync();
            if (!string.IsNullOrWhiteSpace(filePath) && !string.IsNullOrWhiteSpace(selectedText))
            {
                TealKitToolWindowControl.ActiveInstance?.InjectSelectionPrompt(filePath!, selectedText!);
            }
        }
    }
}
