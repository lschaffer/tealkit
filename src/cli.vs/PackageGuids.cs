using System;

namespace TealKit.VisualStudio
{
    internal static class PackageGuids
    {
        public const string PackageGuidString = "7f3a1d4b-9e2c-4a8f-b1e6-5c8d3a2f9e01";
        public static readonly Guid PackageGuid = new Guid(PackageGuidString);

        public const string CommandSetGuidString = "8b4c2e5f-1a3d-4b90-c2f7-6d9e4b3a0f02";
        public static readonly Guid CommandSetGuid = new Guid(CommandSetGuidString);

        public const int ShowToolWindowCommandId = 0x0100;
        public const int ShowToolWindowToolsMenuId = 0x0101;
        public const int AskSelectionCommandId = 0x0102;
    }
}
