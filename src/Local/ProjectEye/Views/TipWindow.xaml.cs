using Project1.UI.Controls;

using System;
using System.Runtime.InteropServices;
using System.Windows.Interop;

namespace ProjectEye.Views
{
    /// <summary>
    /// TipWindow.xaml 的交互逻辑
    /// </summary>
    public partial class TipWindow : Project1UIWindow
    {
        public TipWindow()
        {
            InitializeComponent();
            SourceInitialized += (sender, args) =>
            {
                // A separate overlay is required for each monitor, but none belongs in taskbar previews.
                var handle = new WindowInteropHelper(this).Handle;
                int style = GetWindowLong(handle, -20);
                SetWindowLong(handle, -20, (style | 0x00000080) & ~0x00040000);
            };
        }
        [DllImport("user32.dll", SetLastError = true)]
        private static extern int GetWindowLong(IntPtr handle, int index);
        [DllImport("user32.dll", SetLastError = true)]
        private static extern int SetWindowLong(IntPtr handle, int index, int style);
    }
}
