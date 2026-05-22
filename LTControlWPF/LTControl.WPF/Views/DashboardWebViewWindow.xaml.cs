using System;
using System.Windows;

namespace LTControl.Views
{
    public partial class DashboardWebViewWindow : Window
    {
        public DashboardWebViewWindow(string url)
        {
            InitializeComponent();
            txtUrl.Text = url;
            Navigate(url);
        }

        private void btnOpen_Click(object sender, RoutedEventArgs e)
        {
            Navigate(txtUrl.Text.Trim());
        }

        private void Navigate(string? url)
        {
            if (string.IsNullOrWhiteSpace(url))
            {
                return;
            }
            if (!url.StartsWith("http://", StringComparison.OrdinalIgnoreCase)
                && !url.StartsWith("https://", StringComparison.OrdinalIgnoreCase))
            {
                return;
            }
            browser.Navigate(url);
        }
    }
}
