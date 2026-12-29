using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;

namespace RusskiyViceCityRadio
{
    internal static class Program
    {
        [STAThread]
        static void Main()
        {
            string root = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            string bundledPy = Path.Combine(root, @"radio\runtime\python.exe");
            string venvPy = Path.Combine(root, @"radio\.venv\Scripts\python.exe");
            string pyExe = File.Exists(bundledPy) ? bundledPy : (File.Exists(venvPy) ? venvPy : null);
            string script = Path.Combine(root, @"radio\radio_companion.py");

            if (pyExe == null || !File.Exists(script))
            {
                MessageBox.Show(
                    "Файлы радио не найдены. Запустите RusskiyViceCity-v1.5.1-Installer.exe для установки.",
                    "Русский Вайс-Сити — Радио",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Warning);
                return;
            }

            try
            {
                var psi = new ProcessStartInfo
                {
                    FileName = pyExe,
                    Arguments = "\"" + script + "\"",
                    WorkingDirectory = Path.Combine(root, "radio"),
                    UseShellExecute = false
                };
                Process.Start(psi);
            }
            catch (Exception ex)
            {
                MessageBox.Show("Не удалось запустить радио:\n" + ex.Message,
                    "Русский Вайс-Сити — Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }
    }
}
