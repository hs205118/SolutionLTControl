using LTBLL;
using System;
using System.Windows;
using System.Windows.Input;

namespace LTControl;

public partial class InputPassword : Window
{
    private bool _result = false;

    public InputPassword()
    {
        InitializeComponent();
        DataContext = new BaseModel();
    }

    private void txtInput_KeyDown(object sender, KeyEventArgs e)
    {
        txtErr.Visibility = Visibility.Collapsed;
        if (e.Key == Key.Enter)
        {
            e.Handled = true;
            Verify();
        }
    }

    private void btnOK_Click(object sender, RoutedEventArgs e) => Verify();

    private void Verify()
    {
        var input = txtInput.Password?.Trim();
        if (string.IsNullOrEmpty(input))
        {
            txtErr.Text = LocalizationManager.Instance.Translate("请输入校验码");
            txtErr.Visibility = Visibility.Visible;
            return;
        }

        string correctPassword = $"MI{DateTime.Now:yyyyMMdd}MA";

        if (input.ToUpper() == correctPassword
#if DEBUG
            || input == "1"
#endif
            )
        {
            _result = true;
            DialogResult = true;
            Close();
        }
        else
        {
            txtErr.Text = LocalizationManager.Instance.Translate("校验码错误");
            txtErr.Visibility = Visibility.Visible;
        }
    }

    private void btnClose_Click(object sender, RoutedEventArgs e)
    {
        DialogResult = false;
        Close();
    }
}
