using System;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using Community.VisualStudio.Toolkit;
using Microsoft.VisualStudio.Imaging;
using Microsoft.VisualStudio.Shell;

namespace TealKit.VisualStudio.ToolWindows
{
    public class TealKitToolWindow : BaseToolWindow<TealKitToolWindow>
    {
        public override string GetTitle(int toolWindowId) => "TealKit Coder";

        public override Type PaneType => typeof(Pane);

        public override Task<FrameworkElement> CreateAsync(int toolWindowId, CancellationToken cancellationToken)
        {
            return Task.FromResult<FrameworkElement>(new TealKitToolWindowControl());
        }

        [Guid("a1b2c3d4-5e6f-4789-8abc-def012345678")]
        internal class Pane : ToolkitToolWindowPane
        {
            public Pane()
            {
                BitmapImageMoniker = KnownMonikers.Console;
            }
        }
    }
}
