using System.Threading.Tasks;
using Community.VisualStudio.Toolkit;
using Microsoft.VisualStudio.Shell;
using TealKit.VisualStudio.ToolWindows;

namespace TealKit.VisualStudio.Commands
{
    [Command(PackageGuids.CommandSetGuidString, PackageGuids.ShowToolWindowCommandId)]
    internal sealed class ShowTealKitToolWindowCommand : BaseCommand<ShowTealKitToolWindowCommand>
    {
        protected override Task ExecuteAsync(OleMenuCmdEventArgs e)
        {
            return TealKitToolWindow.ShowAsync();
        }
    }

    [Command(PackageGuids.CommandSetGuidString, PackageGuids.ShowToolWindowToolsMenuId)]
    internal sealed class ShowTealKitToolsMenuCommand : BaseCommand<ShowTealKitToolsMenuCommand>
    {
        protected override Task ExecuteAsync(OleMenuCmdEventArgs e)
        {
            return TealKitToolWindow.ShowAsync();
        }
    }
}
