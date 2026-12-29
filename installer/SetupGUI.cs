using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace RusskiyViceCitySetup
{
    internal static class Program
    {
        [STAThread]
        static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            if (args != null && args.Length >= 2 && args[0] == "--screenshot")
            {
                using (var f = new SetupForm())
                {
                    f.CreateControl();
                    f.PerformLayout();
                    using (var bmp = new Bitmap(f.Width, f.Height))
                    {
                        f.DrawToBitmap(bmp, new Rectangle(0, 0, f.Width, f.Height));
                        bmp.Save(args[1], System.Drawing.Imaging.ImageFormat.Png);
                    }
                }
                return;
            }
            if (args != null && args.Length >= 2 && args[0] == "--selftest")
            {
                using (var f = new SetupForm())
                {
                    f.RunSelfTest(args[1]);
                }
                return;
            }
            Application.Run(new SetupForm());
        }
    }

    public sealed class SetupForm : Form
    {
        private readonly string _rootDir;
        private readonly string _radioDir;
        private readonly bool _isStandalone;

        private readonly CheckedListBox _buildsList;
        private readonly Label _scanStatus;
        private readonly Button _btnBrowseBuild;

        private readonly RadioButton _rbPreset;
        private readonly RadioButton _rbCustom;
        private readonly RadioButton _rbFreeEdge;
        private readonly CheckBox _chkCohost;
        private readonly CheckBox _chkGeminiAI;

        private readonly Panel _customPanel;
        private readonly TextBox _txtHostAName;
        private readonly TextBox _txtHostBName;
        private readonly TextBox _txtHostAFile;
        private readonly TextBox _txtHostBFile;
        private readonly Button _btnPickB;

        private readonly Label _lblGeminiKey;
        private readonly TextBox _txtGeminiKey;
        private readonly LinkLabel _lnkGeminiKey;
        private readonly TextBox _txtFishKey;
        private readonly Label _lblFishKey;
        private readonly LinkLabel _lnkFishKey;
        private readonly TextBox _txtStation;
        private readonly ComboBox _cmbMusicSource;

        private readonly Button _btnInstall;
        private readonly ProgressBar _progress;
        private readonly Label _lblStatus;

        public SetupForm()
        {
            _isStandalone = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip") != null;
            _rootDir = _isStandalone
                ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "RusskiyViceCityRadio")
                : AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            _radioDir = Path.Combine(_rootDir, "radio");

            Text = "Русский Вайс-Сити v1.5.1 — Установщик ИИ-радио для GTA VI";
            Size = new Size(650, 845);
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(20, 21, 34);
            ForeColor = Color.FromArgb(240, 242, 250);
            Font = new Font("Segoe UI", 9.5f);

            // Header
            var header = new Panel
            {
                Dock = DockStyle.Top,
                Height = 72,
                BackColor = Color.FromArgb(28, 26, 48)
            };
            var lblTitle = new Label
            {
                Text = "РУССКИЙ ВАЙС-СИТИ • ИИ-РАДИО ДЛЯ GTA VI",
                Font = new Font("Segoe UI", 13.5f, FontStyle.Bold),
                ForeColor = Color.FromArgb(0, 229, 255),
                Location = new Point(20, 12),
                AutoSize = true
            };
            var lblSub = new Label
            {
                Text = "Живые русские ведущие для Яндекс Музыки, Spotify, VK, YouTube Music и др. • Всё в комплекте",
                Font = new Font("Segoe UI", 9f),
                ForeColor = Color.FromArgb(190, 195, 218),
                Location = new Point(22, 42),
                AutoSize = true
            };
            header.Controls.Add(lblTitle);
            header.Controls.Add(lblSub);
            Controls.Add(header);

            int y = 86;

            // Section 1: Game builds
            var lblS1 = MakeSectionLabel("1. Папка с вашей сборкой GTA VI (VODKA / Vodka Continued / Tequila / VISE)", 20, y);
            Controls.Add(lblS1);
            y += 24;

            _scanStatus = new Label
            {
                Text = "Ищу установленные сборки GTA VI...",
                ForeColor = Color.FromArgb(150, 215, 255),
                Location = new Point(20, y),
                AutoSize = true
            };
            Controls.Add(_scanStatus);

            _btnBrowseBuild = MakeSmallButton("Добавить папку...", 490, y - 4, 128);
            _btnBrowseBuild.Click += (s, e) => BrowseBuildFolder();
            Controls.Add(_btnBrowseBuild);
            y += 26;

            _buildsList = new CheckedListBox
            {
                Location = new Point(20, y),
                Size = new Size(598, 92),
                BackColor = Color.FromArgb(30, 32, 52),
                ForeColor = Color.White,
                BorderStyle = BorderStyle.FixedSingle,
                CheckOnClick = true
            };
            Controls.Add(_buildsList);
            y += 104;

            // Section 2: Voices
            Controls.Add(MakeSectionLabel("2. Голоса ведущих", 20, y));
            y += 24;

            _rbPreset = new RadioButton
            {
                Text = "Готовые живые голоса ведущих (Рекомендуется — ключ Fish Audio, работает в РФ без VPN)",
                Location = new Point(24, y),
                Size = new Size(595, 22),
                Checked = true,
                ForeColor = Color.FromArgb(130, 255, 190)
            };
            y += 24;
            _rbCustom = new RadioButton
            {
                Text = "Свои голоса (записи .wav / .flac по 10–30 сек — ключ Fish Audio, без VPN)",
                Location = new Point(24, y),
                Size = new Size(595, 22),
                ForeColor = Color.FromArgb(170, 225, 255)
            };
            y += 24;
            _rbFreeEdge = new RadioButton
            {
                Text = "Бесплатные русские голоса без ключей и без VPN (Microsoft Edge — запуск сразу!)",
                Location = new Point(24, y),
                Size = new Size(595, 22),
                ForeColor = Color.FromArgb(220, 222, 235)
            };
            Controls.Add(_rbPreset);
            Controls.Add(_rbCustom);
            Controls.Add(_rbFreeEdge);
            y += 26;

            _chkCohost = new CheckBox
            {
                Text = "Включить соведущую (2 ведущих в эфире — живые диалоги и смены)",
                Location = new Point(24, y),
                Size = new Size(595, 22),
                Checked = true,
                ForeColor = Color.FromArgb(255, 220, 140)
            };
            _chkCohost.CheckedChanged += (s, e) => RefreshVoiceUI();
            Controls.Add(_chkCohost);
            y += 24;

            _chkGeminiAI = new CheckBox
            {
                Text = "Уникальные ИИ-диалоги через Google Gemini (опционально — в РФ нужен VPN для ключа)",
                Location = new Point(24, y),
                Size = new Size(595, 22),
                Checked = false,
                ForeColor = Color.FromArgb(255, 175, 145)
            };
            _chkGeminiAI.CheckedChanged += (s, e) => RefreshVoiceUI();
            Controls.Add(_chkGeminiAI);
            y += 28;

            // Always-visible host names (works for all 3 voice modes!)
            Controls.Add(new Label { Text = "Имя ведущего:", Location = new Point(20, y + 3), AutoSize = true });
            _txtHostBName = MakeTextBox("Антон", 130, y, 160);
            Controls.Add(_txtHostBName);

            Controls.Add(new Label { Text = "Имя соведущей:", Location = new Point(310, y + 3), AutoSize = true });
            _txtHostAName = MakeTextBox("Настя", 430, y, 185);
            Controls.Add(_txtHostAName);
            y += 32;

            // Custom voices sub-panel (audio file pickers only)
            _customPanel = new Panel
            {
                Location = new Point(20, y),
                Size = new Size(598, 68),
                BackColor = Color.FromArgb(28, 30, 48),
                Visible = false
            };
            _customPanel.Controls.Add(new Label { Text = "Голос ведущего:", Location = new Point(8, 11), AutoSize = true });
            _txtHostBFile = MakeTextBox("", 126, 8, 360);
            var btnPickB = MakeSmallButton("Файл 1...", 494, 6, 94);
            btnPickB.Click += (s, e) => PickAudio(_txtHostBFile);

            _customPanel.Controls.Add(new Label { Text = "Голос соведущей:", Location = new Point(8, 41), AutoSize = true });
            _txtHostAFile = MakeTextBox("", 126, 38, 360);
            _btnPickB = MakeSmallButton("Файл 2...", 494, 36, 94);
            _btnPickB.Click += (s, e) => PickAudio(_txtHostAFile);

            _customPanel.Controls.AddRange(new Control[] { _txtHostBFile, btnPickB, _txtHostAFile, _btnPickB });
            Controls.Add(_customPanel);
            y += 76;

            // Section 3: API Keys & Station Name
            Controls.Add(MakeSectionLabel("3. Бесплатные ключи и название станции (хранятся только у вас на ПК)", 20, y));
            y += 26;

            _lblGeminiKey = new Label { Text = "Google Gemini (нужен VPN):", Location = new Point(20, y + 3), AutoSize = true };
            _txtGeminiKey = MakeTextBox("", 195, y, 300);
            _lnkGeminiKey = MakeLink("Получить ↗", 505, y + 3, "https://aistudio.google.com/apikey");
            Controls.Add(_lblGeminiKey);
            Controls.Add(_txtGeminiKey);
            Controls.Add(_lnkGeminiKey);
            y += 34;

            _lblFishKey = new Label { Text = "Fish Audio API Key:", Location = new Point(20, y + 3), AutoSize = true };
            _txtFishKey = MakeTextBox("", 195, y, 300);
            _lnkFishKey = MakeLink("Получить ↗", 505, y + 3, "https://fish.audio/app/api-keys/");
            Controls.Add(_lblFishKey);
            Controls.Add(_txtFishKey);
            Controls.Add(_lnkFishKey);
            y += 34;

            Controls.Add(new Label { Text = "Название радиостанции:", Location = new Point(20, y + 3), AutoSize = true });
            _txtStation = MakeTextBox("Русский Вайс-Сити", 195, y, 300);
            Controls.Add(_txtStation);
            y += 34;

            Controls.Add(new Label { Text = "Источник музыки:", Location = new Point(20, y + 3), AutoSize = true });
            _cmbMusicSource = new ComboBox
            {
                Location = new Point(195, y),
                Size = new Size(420, 24),
                DropDownStyle = ComboBoxStyle.DropDownList,
                BackColor = Color.FromArgb(30, 32, 52),
                ForeColor = Color.White,
                FlatStyle = FlatStyle.Flat
            };
            _cmbMusicSource.Items.AddRange(new object[]
            {
                "Авто — любой плеер (Яндекс Музыка, Spotify, VK, YouTube Music, Apple Music)",
                "Только Яндекс Музыка",
                "Только Spotify",
                "Только браузер (YouTube Music / VK / SoundCloud)"
            });
            _cmbMusicSource.SelectedIndex = 0;
            Controls.Add(_cmbMusicSource);
            y += 42;

            // Install button + progress
            _btnInstall = new Button
            {
                Text = "УСТАНОВИТЬ РАДИО",
                Location = new Point(20, y),
                Size = new Size(598, 46),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(255, 46, 136),
                ForeColor = Color.White,
                Font = new Font("Segoe UI", 11.5f, FontStyle.Bold),
                Cursor = Cursors.Hand
            };
            _btnInstall.FlatAppearance.BorderSize = 0;
            _btnInstall.Click += async (s, e) => await RunInstallAsync();
            Controls.Add(_btnInstall);
            y += 56;

            _progress = new ProgressBar
            {
                Location = new Point(20, y),
                Size = new Size(598, 16),
                Style = ProgressBarStyle.Continuous
            };
            Controls.Add(_progress);
            y += 24;

            _lblStatus = new Label
            {
                Text = "Готово к установке. Встроенный Python и все библиотеки уже в комплекте!",
                Location = new Point(20, y),
                Size = new Size(598, 40),
                ForeColor = Color.FromArgb(180, 190, 215)
            };
            Controls.Add(_lblStatus);

            _rbPreset.CheckedChanged += (s, e) => RefreshVoiceUI();
            _rbCustom.CheckedChanged += (s, e) => RefreshVoiceUI();
            _rbFreeEdge.CheckedChanged += (s, e) => RefreshVoiceUI();
            RefreshVoiceUI();

            Load += (s, e) => StartAutoScan();
        }

        private Label MakeSectionLabel(string text, int x, int y)
        {
            return new Label
            {
                Text = text,
                Location = new Point(x, y),
                AutoSize = true,
                Font = new Font("Segoe UI", 10f, FontStyle.Bold),
                ForeColor = Color.FromArgb(0, 229, 255)
            };
        }

        private TextBox MakeTextBox(string val, int x, int y, int w)
        {
            return new TextBox
            {
                Text = val,
                Location = new Point(x, y),
                Size = new Size(w, 24),
                BackColor = Color.FromArgb(30, 32, 52),
                ForeColor = Color.White,
                BorderStyle = BorderStyle.FixedSingle
            };
        }

        private Button MakeSmallButton(string text, int x, int y, int w)
        {
            var b = new Button
            {
                Text = text,
                Location = new Point(x, y),
                Size = new Size(w, 26),
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(46, 50, 82),
                ForeColor = Color.White,
                Cursor = Cursors.Hand
            };
            b.FlatAppearance.BorderColor = Color.FromArgb(80, 90, 140);
            return b;
        }

        private LinkLabel MakeLink(string text, int x, int y, string url)
        {
            var l = new LinkLabel
            {
                Text = text,
                Location = new Point(x, y),
                AutoSize = true,
                LinkColor = Color.FromArgb(0, 229, 255),
                ActiveLinkColor = Color.White
            };
            l.LinkClicked += (s, e) =>
            {
                try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); } catch { }
            };
            return l;
        }

        private void RefreshVoiceUI()
        {
            _customPanel.Visible = _rbCustom.Checked;
            bool cohost = _chkCohost.Checked;
            _txtHostAName.Enabled = cohost;
            _txtHostAFile.Enabled = cohost;
            _btnPickB.Enabled = cohost;

            bool needFish = !_rbFreeEdge.Checked;
            _lblFishKey.Enabled = needFish;
            _txtFishKey.Enabled = needFish;
            _lnkFishKey.Enabled = needFish;

            bool needGemini = _chkGeminiAI.Checked;
            _lblGeminiKey.Enabled = needGemini;
            _txtGeminiKey.Enabled = needGemini;
            _lnkGeminiKey.Enabled = needGemini;
        }

        private void PickAudio(TextBox target)
        {
            using (var dlg = new OpenFileDialog())
            {
                dlg.Filter = "Аудиофайлы (*.flac;*.wav)|*.flac;*.wav|Все файлы (*.*)|*.*";
                dlg.Title = "Выберите запись голоса (10–30 секунд)";
                if (dlg.ShowDialog(this) == DialogResult.OK)
                    target.Text = dlg.FileName;
            }
        }

        private void BrowseBuildFolder()
        {
            using (var dlg = new FolderBrowserDialog())
            {
                dlg.Description = "Выберите папку вашей сборки GTA VI (VODKA / Tequila / Americas) или папку scripts";
                if (dlg.ShowDialog(this) == DialogResult.OK && Directory.Exists(dlg.SelectedPath))
                {
                    string p = ResolveScriptsDir(dlg.SelectedPath);
                    AddBuildIfMissing(p, true);
                    _scanStatus.Text = "Выбрано сборок: " + _buildsList.CheckedItems.Count;
                }
            }
        }

        private string ResolveScriptsDir(string folder)
        {
            if (string.Equals(Path.GetFileName(folder.TrimEnd('\\')), "scripts", StringComparison.OrdinalIgnoreCase))
                return folder;
            foreach (var sub in new[] { "scripts", @"app\scripts", @"Radio\scripts", @"VISE\scripts", @"plugins\scripts" })
            {
                string cand = Path.Combine(folder, sub);
                if (Directory.Exists(cand)) return cand;
            }
            return Path.Combine(folder, "scripts");
        }

        private void AddBuildIfMissing(string path, bool check)
        {
            for (int i = 0; i < _buildsList.Items.Count; i++)
            {
                if (string.Equals(_buildsList.Items[i].ToString(), path, StringComparison.OrdinalIgnoreCase))
                    return;
            }
            int idx = _buildsList.Items.Add(path);
            _buildsList.SetItemChecked(idx, check);
        }

        private void StartAutoScan()
        {
            Task.Run(() =>
            {
                var found = ScanForScriptsDirs();
                BeginInvoke((Action)(() =>
                {
                    foreach (var d in found) AddBuildIfMissing(d, true);
                    if (found.Count > 0)
                        _scanStatus.Text = "Автоматически найдено сборок: " + found.Count + " (отметьте нужные)";
                    else
                        _scanStatus.Text = "Сборки не найдены автоматически — нажмите «Добавить папку...»";
                }));
            });
        }

        private static List<string> ScanForScriptsDirs()
        {
            var result = new List<string>();
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            Action<string> tryAdd = dir =>
            {
                if (string.IsNullOrWhiteSpace(dir)) return;
                string parent = Path.GetDirectoryName(dir.TrimEnd('\\')) ?? "";
                if (!Directory.Exists(dir) && !Directory.Exists(parent)) return;
                string full = Path.GetFullPath(dir).TrimEnd('\\');
                if (seen.Add(full)) result.Add(full);
            };

            // Scan top-level game directories on all fixed drives
            foreach (var drv in DriveInfo.GetDrives())
            {
                if (!drv.IsReady || drv.DriveType != DriveType.Fixed) continue;
                var roots = new[] { drv.RootDirectory.FullName, Path.Combine(drv.RootDirectory.FullName, "Games"), Path.Combine(drv.RootDirectory.FullName, "Игры") };
                foreach (var r in roots)
                {
                    if (!Directory.Exists(r)) continue;
                    string[] subDirs;
                    try { subDirs = Directory.GetDirectories(r); } catch { continue; }
                    foreach (var gd in subDirs)
                    {
                        string name = Path.GetFileName(gd) ?? "";
                        if (!Regex.IsMatch(name, "GTA|VODKA|Tequila|Americas|VISE|Vice", RegexOptions.IgnoreCase)) continue;
                        WalkForScripts(gd, 0, 4, tryAdd);
                    }
                }
            }
            return result;
        }

        private static void WalkForScripts(string dir, int depth, int maxDepth, Action<string> onFound)
        {
            if (depth > maxDepth) return;
            // Also detect fresh VODKA / Vodka Continued / Tequila / Americas builds that don't have VISE or scripts/ yet!
            if (SafeHasFiles(dir, "vodka*.exe") || SafeHasFiles(dir, "tequila*.exe") || SafeHasFiles(dir, "americas*.exe"))
            {
                onFound(Path.Combine(dir, "scripts"));
            }
            string[] subs;
            try { subs = Directory.GetDirectories(dir); } catch { return; }
            foreach (var s in subs)
            {
                string name = Path.GetFileName(s) ?? "";
                if (name.Equals(".venv", StringComparison.OrdinalIgnoreCase) ||
                    name.Equals("Lib", StringComparison.OrdinalIgnoreCase) ||
                    name.Equals("site-packages", StringComparison.OrdinalIgnoreCase) ||
                    name.IndexOf("backup", StringComparison.OrdinalIgnoreCase) >= 0)
                    continue;

                if (name.Equals("scripts", StringComparison.OrdinalIgnoreCase))
                {
                    string parent = Path.GetDirectoryName(s) ?? "";
                    bool looksLikeVise =
                        File.Exists(Path.Combine(parent, "vise.log")) ||
                        Directory.Exists(Path.Combine(parent, "plugins")) ||
                        File.Exists(Path.Combine(s, "vicefm.luau")) ||
                        SafeHasFiles(s, "*.luau") ||
                        SafeHasFiles(parent, "*vodka*.exe") ||
                        SafeHasFiles(parent, "*tequila*.exe");
                    if (looksLikeVise) onFound(s);
                }
                WalkForScripts(s, depth + 1, maxDepth, onFound);
            }
        }

        private static bool SafeHasFiles(string dir, string pattern)
        {
            try { return Directory.GetFiles(dir, pattern).Length > 0; } catch { return false; }
        }

        private async Task RunInstallAsync()
        {
            string geminiKey = _txtGeminiKey.Text.Trim();
            string fishKey = _txtFishKey.Text.Trim();
            string station = string.IsNullOrWhiteSpace(_txtStation.Text) ? "Русский Вайс-Сити" : _txtStation.Text.Trim();

            bool useGeminiAI = _chkGeminiAI.Checked;
            if (useGeminiAI && string.IsNullOrWhiteSpace(geminiKey))
            {
                MessageBox.Show(this, "Вы включили уникальные ИИ-диалоги через Google Gemini — вставьте ключ Google (в РФ нужен VPN) или снимите галочку, чтобы радио работало без Google-ключа и без VPN.",
                    "Нужен ключ Google (или снимите галочку)", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }

            string voiceMode = _rbFreeEdge.Checked ? "edge_free" : (_rbCustom.Checked ? "custom" : "preset_anton_nastya");
            if ((voiceMode == "preset_anton_nastya" || voiceMode == "custom") && string.IsNullOrWhiteSpace(fishKey))
            {
                var r = MessageBox.Show(this,
                    "Ключ Fish Audio не указан — радио автоматически будет использовать бесплатные русские голоса Microsoft Edge (без ключей и без VPN).\n\nПродолжить установку?",
                    "Fish Audio ключ не указан", MessageBoxButtons.YesNo, MessageBoxIcon.Information);
                if (r != DialogResult.Yes) return;
                voiceMode = "edge_free";
            }
            bool cohostEnabled = _chkCohost.Checked;
            string hostA = string.IsNullOrWhiteSpace(_txtHostAName.Text) ? "Настя" : _txtHostAName.Text.Trim();
            string hostB = string.IsNullOrWhiteSpace(_txtHostBName.Text) ? "Антон" : _txtHostBName.Text.Trim();

            string[] srcMap = new[] { "auto", "yandex", "spotify", "browser" };
            string musicSource = (_cmbMusicSource.SelectedIndex >= 0 && _cmbMusicSource.SelectedIndex < srcMap.Length)
                ? srcMap[_cmbMusicSource.SelectedIndex] : "auto";

            var selectedDirs = new List<string>();
            foreach (var item in _buildsList.CheckedItems) selectedDirs.Add(item.ToString());

            _btnInstall.Enabled = false;
            _progress.Value = 10;
            _lblStatus.Text = _isStandalone ? "Распаковываю встроенный комплект (Python + радио + голоса)..." : "Копирую скрипты радио в выбранные сборки GTA VI...";

            try
            {
                string viseLog = "";
                await Task.Run(() =>
                {
                    // 0. If standalone single-EXE installer, extract embedded payload.zip into _rootDir
                    if (_isStandalone)
                    {
                        ExtractEmbeddedPayload(_rootDir);
                        BeginInvoke((Action)(() =>
                        {
                            _progress.Value = 55;
                            _lblStatus.Text = "Устанавливаю VISE, плагины и скрипты радио в выбранные сборки GTA VI...";
                        }));
                    }

                    // 1. Auto-check & install VISE 0.9.5 core + radio ASI plugins if missing in game folder, then copy Luau scripts
                    string viseBundleDir = Path.Combine(_rootDir, "vise_bundle");
                    string radioPluginsDir = Path.Combine(_rootDir, "radio_plugins");
                    foreach (var sDir in selectedDirs)
                    {
                        Directory.CreateDirectory(sDir);
                        string gameDir = Path.GetDirectoryName(sDir.TrimEnd('\\')) ?? "";

                        if (!string.IsNullOrEmpty(gameDir) && Directory.Exists(gameDir))
                        {
                            // A) Install VISE 0.9.5 core if missing
                            if (Directory.Exists(viseBundleDir))
                            {
                                bool hasVise =
                                    File.Exists(Path.Combine(gameDir, "vise_core.dll")) &&
                                    File.Exists(Path.Combine(gameDir, "xinput1_4.dll")) &&
                                    File.Exists(Path.Combine(gameDir, @"plugins\vise-luau.asi"));
                                if (!hasVise)
                                {
                                    BeginInvoke((Action)(() => _lblStatus.Text = "VISE не найден — устанавливаю VISE 0.9.5 в " + gameDir + "..."));
                                    CopyDirectoryMerge(viseBundleDir, gameDir, overwriteExistingConfig: false);
                                }
                            }

                            // B) Install in-game radio ASI plugins if missing (zero-to-ready setup!)
                            if (Directory.Exists(radioPluginsDir))
                            {
                                string pluginsDst = Path.Combine(gameDir, "plugins");
                                Directory.CreateDirectory(pluginsDst);
                                bool hasRadioPlugin = File.Exists(Path.Combine(pluginsDst, "yandex_radio.asi"));
                                if (!hasRadioPlugin)
                                {
                                    BeginInvoke((Action)(() => _lblStatus.Text = "Устанавливаю плагины радиостанции (ASI) в " + pluginsDst + "..."));
                                }
                                CopyDirectoryMerge(radioPluginsDir, pluginsDst, overwriteExistingConfig: false);
                            }
                        }

                        var pairs = new[]
                        {
                            new[] { Path.Combine(_rootDir, @"scripts\vicefm.luau"), Path.Combine(sDir, "vicefm.luau") },
                            new[] { Path.Combine(_rootDir, @"scripts\vi_radio_icon.luau"), Path.Combine(sDir, "vi_radio_icon.luau") },
                            new[] { Path.Combine(_rootDir, @"scripts\vi_radio_sunset.png"), Path.Combine(sDir, "vi_radio_sunset.png") },
                            new[] { Path.Combine(_rootDir, @"config\gta6_mods_config.json"), Path.Combine(sDir, "gta6_mods_config.json") }
                        };
                        foreach (var pair in pairs)
                        {
                            if (!File.Exists(pair[0])) continue;
                            if (File.Exists(pair[1])) File.Copy(pair[1], pair[1] + ".bak", true);
                            File.Copy(pair[0], pair[1], true);
                        }
                        if (string.IsNullOrEmpty(viseLog))
                        {
                            string p1 = Path.GetDirectoryName(sDir) ?? "";
                            string p2 = Path.GetDirectoryName(p1) ?? "";
                            foreach (var cand in new[] { Path.Combine(p1, "vise.log"), Path.Combine(p2, "vise.log") })
                            {
                                if (File.Exists(cand)) { viseLog = cand; break; }
                            }
                        }
                    }

                    // 2. Copy custom voice files if chosen
                    if (voiceMode == "custom")
                    {
                        string customDir = Path.Combine(_radioDir, @"voices\custom");
                        Directory.CreateDirectory(customDir);
                        if (File.Exists(_txtHostAFile.Text.Trim()))
                        {
                            string ext = Path.GetExtension(_txtHostAFile.Text.Trim()).ToLowerInvariant();
                            File.Copy(_txtHostAFile.Text.Trim(), Path.Combine(customDir, "host_a_1" + ext), true);
                        }
                        if (cohostEnabled && File.Exists(_txtHostBFile.Text.Trim()))
                        {
                            string ext = Path.GetExtension(_txtHostBFile.Text.Trim()).ToLowerInvariant();
                            File.Copy(_txtHostBFile.Text.Trim(), Path.Combine(customDir, "host_b_1" + ext), true);
                        }
                    }

                    // 3. Write radio/.env (UTF-8 no BOM)
                    Directory.CreateDirectory(_radioDir);
                    string envText = string.Join("\r\n", new[]
                    {
                        "MUSIC_SOURCE=" + musicSource,
                        "VOICE_MODE=" + voiceMode,
                        "USE_GEMINI_AI=" + (useGeminiAI ? "1" : "0"),
                        "COHOST_ENABLED=" + (cohostEnabled ? "1" : "0"),
                        "GEMINI_API_KEY=" + (useGeminiAI ? geminiKey : ""),
                        "FISH_API_KEY=" + (voiceMode == "edge_free" ? "" : fishKey),
                        "FISH_VOICE_HOST_A=",
                        "FISH_VOICE_HOST_B=",
                        "VISE_LOG_PATH=" + viseLog,
                        "RADIO_LOG_PATH=",
                        "STATION_NAME=" + station,
                        "HOST_A_NAME=" + hostA,
                        "HOST_B_NAME=" + hostB
                    }) + "\r\n";
                    File.WriteAllText(Path.Combine(_radioDir, ".env"), envText, new UTF8Encoding(false));

                    // 4. Create Desktop shortcut via WScript.Shell
                    try
                    {
                        string desk = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                        string lnkPath = Path.Combine(desk, "Русский Вайс-Сити — Радио (GTA VI).lnk");
                        Type shellType = Type.GetTypeFromProgID("WScript.Shell");
                        dynamic shell = Activator.CreateInstance(shellType);
                        dynamic shortcut = shell.CreateShortcut(lnkPath);
                        string radioExe = Path.Combine(_rootDir, "RusskiyViceCity-Radio.exe");
                        shortcut.TargetPath = File.Exists(radioExe) ? radioExe : Path.Combine(_rootDir, "Start-Radio.cmd");
                        shortcut.WorkingDirectory = _rootDir;
                        shortcut.Description = "Запуск ИИ-радио «Русский Вайс-Сити» для GTA VI";
                        shortcut.Save();
                    }
                    catch { }

                    // 5. Full dependency & installation self-check (auto-installs missing VC++ / Python / libraries)
                    BeginInvoke((Action)(() =>
                    {
                        _progress.Value = 75;
                        _lblStatus.Text = "Проверяю все компоненты (VC++, Python, библиотеки, скрипты)...";
                    }));
                    VerifyAndAutoInstallDependencies(selectedDirs, voiceMode);
                });

                _progress.Value = 100;
                _lblStatus.ForeColor = Color.FromArgb(120, 255, 175);
                _lblStatus.Text = "Проверка пройдена! Все компоненты установлены, ярлык создан на рабочем столе.";

                var ans = MessageBox.Show(this,
                    "Радио «" + station + "» успешно установлено!\n\n" +
                    "1. Включите свой плейлист (Яндекс Музыка, Spotify, VK Музыка, YouTube Music, Apple Music или браузер).\n" +
                    "2. Запустите ярлык «Русский Вайс-Сити — Радио (GTA VI)» на рабочем столе.\n" +
                    "3. Заходите в GTA VI!\n\n" +
                    "Запустить радио прямо сейчас?",
                    "Готово!", MessageBoxButtons.YesNo, MessageBoxIcon.Information);

                if (ans == DialogResult.Yes)
                {
                    string radioExe = Path.Combine(_rootDir, "RusskiyViceCity-Radio.exe");
                    string starter = File.Exists(radioExe) ? radioExe : Path.Combine(_rootDir, "Start-Radio.cmd");
                    if (File.Exists(starter))
                        Process.Start(new ProcessStartInfo(starter) { WorkingDirectory = _rootDir, UseShellExecute = true });
                }
            }
            catch (Exception ex)
            {
                _progress.Value = 0;
                _lblStatus.ForeColor = Color.FromArgb(255, 120, 120);
                _lblStatus.Text = "Ошибка: " + ex.Message;
                MessageBox.Show(this, "Ошибка установки:\n" + ex.Message, "Ошибка", MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
            finally
            {
                _btnInstall.Enabled = true;
            }
        }

        private void VerifyAndAutoInstallDependencies(List<string> selectedDirs, string voiceMode)
        {
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;

            // A) Check Visual C++ 2015-2022 x64 Runtime (required by numpy & soundfile on fresh Windows)
            string sys32 = Environment.GetFolderPath(Environment.SpecialFolder.System);
            if (!File.Exists(Path.Combine(sys32, "vcruntime140.dll")) || !File.Exists(Path.Combine(sys32, "vcruntime140_1.dll")))
            {
                BeginInvoke((Action)(() => _lblStatus.Text = "Устанавливаю Microsoft Visual C++ x64 Runtime..."));
                string vcSetup = Path.Combine(Path.GetTempPath(), "vc_redist.x64.exe");
                try
                {
                    using (var wc = new WebClient())
                        wc.DownloadFile("https://aka.ms/vs/17/release/vc_redist.x64.exe", vcSetup);
                    RunHidden(vcSetup, "/install /quiet /norestart", 120000);
                }
                catch { }
                finally { try { if (File.Exists(vcSetup)) File.Delete(vcSetup); } catch { } }
            }

            // B) Check Python runtime & test importing all required packages
            string pyExe = Path.Combine(_radioDir, @"runtime\python.exe");
            string venvPy = Path.Combine(_radioDir, @".venv\Scripts\python.exe");
            string testCmd = "-c \"import numpy, aiohttp, soundfile, pycaw, dotenv, edge_tts; import winrt.windows.media.control; import vice_radio_engine, radio_companion\"";

            bool ok = (File.Exists(pyExe) && RunHidden(pyExe, testCmd, 30000, _radioDir) == 0) ||
                      (File.Exists(venvPy) && RunHidden(venvPy, testCmd, 30000, _radioDir) == 0);

            if (!ok)
            {
                BeginInvoke((Action)(() => _lblStatus.Text = "Доустанавливаю недостающий Python и библиотеки..."));
                string sysPy = FindOrInstallSystemPython();
                if (!string.IsNullOrEmpty(sysPy))
                {
                    string venvDir = Path.Combine(_radioDir, ".venv");
                    if (!Directory.Exists(venvDir))
                        RunHidden(sysPy, "-m venv \"" + venvDir + "\"", 90000);
                    string pipExe = Path.Combine(venvDir, @"Scripts\pip.exe");
                    string reqFile = Path.Combine(_radioDir, "requirements.txt");
                    if (File.Exists(pipExe) && File.Exists(reqFile))
                        RunHidden(pipExe, "install -r \"" + reqFile + "\" -q", 180000);
                    ok = File.Exists(venvPy) && RunHidden(venvPy, testCmd, 30000, _radioDir) == 0;
                }
            }

            if (!ok)
                throw new InvalidOperationException("Не удалось проверить Python-компоненты. Проверьте подключение к интернету и антивирус.");

            // C) Verify VISE core + radio ASI plugins + installed Luau scripts in selected game folders
            foreach (var sDir in selectedDirs)
            {
                string gameDir = Path.GetDirectoryName(sDir.TrimEnd('\\')) ?? "";
                if (!string.IsNullOrEmpty(gameDir) && Directory.Exists(gameDir))
                {
                    if (!File.Exists(Path.Combine(gameDir, "vise_core.dll")) ||
                        !File.Exists(Path.Combine(gameDir, @"plugins\vise-luau.asi")))
                    {
                        throw new InvalidOperationException("VISE не установлен в папке игры: " + gameDir);
                    }
                    if (!File.Exists(Path.Combine(gameDir, @"plugins\yandex_radio.asi")))
                    {
                        throw new InvalidOperationException("Плагин радиостанции (yandex_radio.asi) не установлен в: " + Path.Combine(gameDir, "plugins"));
                    }
                }
                foreach (var fn in new[] { "vicefm.luau", "vi_radio_icon.luau", "vi_radio_sunset.png", "gta6_mods_config.json" })
                {
                    string target = Path.Combine(sDir, fn);
                    if (!File.Exists(target))
                        throw new InvalidOperationException("Не найден установленный файл: " + target);
                }
            }

            // D) Verify .env and preset voice refs if preset mode chosen
            if (!File.Exists(Path.Combine(_radioDir, ".env")))
                throw new InvalidOperationException("Файл конфигурации radio\\.env не создан.");
            if (voiceMode == "preset_anton_nastya")
            {
                string presetDir = Path.Combine(_radioDir, @"voices\presets\anton_nastya");
                if (!Directory.Exists(presetDir) || Directory.GetFiles(presetDir, "*.flac").Length < 2)
                    throw new InvalidOperationException("Встроенные эталоны голосов не найдены в radio\\voices\\presets\\anton_nastya.");
            }
        }

        private string FindOrInstallSystemPython()
        {
            string localApp = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            var candidates = new[]
            {
                Path.Combine(localApp, @"Programs\Python\Python312\python.exe"),
                Path.Combine(localApp, @"Programs\Python\Python311\python.exe"),
                Path.Combine(localApp, @"Programs\Python\Python310\python.exe"),
                @"C:\Python312\python.exe",
                @"C:\Python311\python.exe",
                @"C:\Python310\python.exe"
            };
            foreach (var c in candidates)
                if (File.Exists(c)) return c;

            // Try winget first, then official python.org silent installer
            RunHidden("winget", "install -e --id Python.Python.3.11 --silent --accept-package-agreements --accept-source-agreements", 180000);
            foreach (var c in candidates)
                if (File.Exists(c)) return c;

            string pySetup = Path.Combine(Path.GetTempPath(), "python-3.11.9-amd64.exe");
            try
            {
                using (var wc = new WebClient())
                    wc.DownloadFile("https://www.python.org/ftp/python/3.11.9/python-3.11.9-amd64.exe", pySetup);
                RunHidden(pySetup, "/quiet InstallAllUsers=0 PrependPath=1 Include_test=0 Include_doc=0", 180000);
            }
            catch { }
            finally { try { if (File.Exists(pySetup)) File.Delete(pySetup); } catch { } }

            foreach (var c in candidates)
                if (File.Exists(c)) return c;
            return null;
        }

        private static void ExtractEmbeddedPayload(string targetRoot)
        {
            using (var resStream = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
            {
                if (resStream == null) throw new InvalidOperationException("Встроенный архив не найден.");
                string tmpZip = Path.Combine(Path.GetTempPath(), "rvc_payload_" + Guid.NewGuid().ToString("N") + ".zip");
                try
                {
                    using (var fs = File.Create(tmpZip)) resStream.CopyTo(fs);
                    Directory.CreateDirectory(targetRoot);
                    using (var archive = ZipFile.OpenRead(tmpZip))
                    {
                        foreach (var entry in archive.Entries)
                        {
                            string norm = (entry.FullName ?? "").Replace('\\', '/').TrimStart('/');
                            if (string.IsNullOrEmpty(norm)) continue;

                            // Strip top-level wrapper folder (e.g. "GTA6-Russkiy-Vice-City-v1.5.1/")
                            int slash = norm.IndexOf('/');
                            string rel = slash >= 0 ? norm.Substring(slash + 1) : norm;
                            if (string.IsNullOrEmpty(rel)) continue;

                            bool isDir = norm.EndsWith("/") || string.IsNullOrEmpty(entry.Name);
                            string dest = Path.GetFullPath(Path.Combine(targetRoot, rel.Replace('/', '\\')));

                            if (isDir)
                            {
                                Directory.CreateDirectory(dest);
                            }
                            else
                            {
                                string parentDir = Path.GetDirectoryName(dest);
                                if (!string.IsNullOrEmpty(parentDir))
                                    Directory.CreateDirectory(parentDir);
                                entry.ExtractToFile(dest, true);
                            }
                        }
                    }
                }
                finally
                {
                    try { if (File.Exists(tmpZip)) File.Delete(tmpZip); } catch { }
                }
            }
        }

        public void RunSelfTest(string testRoot)
        {
            string installDir = Path.Combine(testRoot, "installed_app");
            string mockGameDir = Path.Combine(testRoot, "mock_vodka");
            string mockScripts = Path.Combine(mockGameDir, "scripts");
            Directory.CreateDirectory(mockGameDir);
            Directory.CreateDirectory(mockScripts);

            // 1. Test full embedded payload extraction
            ExtractEmbeddedPayload(installDir);

            // 2. Test VISE + radio plugins + Luau scripts install into mock VODKA build
            CopyDirectoryMerge(Path.Combine(installDir, "vise_bundle"), mockGameDir, overwriteExistingConfig: false);
            CopyDirectoryMerge(Path.Combine(installDir, "radio_plugins"), Path.Combine(mockGameDir, "plugins"), overwriteExistingConfig: false);
            File.Copy(Path.Combine(installDir, @"scripts\vicefm.luau"), Path.Combine(mockScripts, "vicefm.luau"), true);
            File.Copy(Path.Combine(installDir, @"scripts\vi_radio_icon.luau"), Path.Combine(mockScripts, "vi_radio_icon.luau"), true);
            File.Copy(Path.Combine(installDir, @"scripts\vi_radio_sunset.png"), Path.Combine(mockScripts, "vi_radio_sunset.png"), true);
            File.Copy(Path.Combine(installDir, @"config\gta6_mods_config.json"), Path.Combine(mockScripts, "gta6_mods_config.json"), true);

            // 3. Test Python + all libs + edge_tts + radio_companion + vice_radio_engine
            string pyExe = Path.Combine(installDir, @"radio\runtime\python.exe");
            int rc = RunHidden(pyExe, "-c \"import numpy, aiohttp, soundfile, pycaw, dotenv, edge_tts; import winrt.windows.media.control; import vice_radio_engine, radio_companion\"", 30000, Path.Combine(installDir, "radio"));
            if (rc != 0) throw new InvalidOperationException("SelfTest Python check failed with rc=" + rc);

            // 4. Verify all critical files exist
            foreach (var f in new[]
            {
                Path.Combine(installDir, "RusskiyViceCity-Radio.exe"),
                Path.Combine(mockGameDir, "vise_core.dll"),
                Path.Combine(mockGameDir, "xinput1_4.dll"),
                Path.Combine(mockGameDir, @"plugins\vise-luau.asi"),
                Path.Combine(mockGameDir, @"plugins\yandex_radio.asi"),
                Path.Combine(mockScripts, "vicefm.luau"),
                Path.Combine(mockScripts, "vi_radio_sunset.png")
            })
            {
                if (!File.Exists(f)) throw new InvalidOperationException("SelfTest missing: " + f);
            }
            File.WriteAllText(Path.Combine(testRoot, "SELFTEST_OK.txt"), "ALL CHECKS PASSED");
        }

        private static void CopyDirectoryMerge(string srcDir, string dstDir, bool overwriteExistingConfig)
        {
            Directory.CreateDirectory(dstDir);
            foreach (var file in Directory.GetFiles(srcDir))
            {
                string name = Path.GetFileName(file);
                string dst = Path.Combine(dstDir, name);
                bool isConfig = name.EndsWith(".ini", StringComparison.OrdinalIgnoreCase) ||
                                name.EndsWith(".toml", StringComparison.OrdinalIgnoreCase);
                if (!overwriteExistingConfig && isConfig && File.Exists(dst))
                    continue;
                File.Copy(file, dst, true);
            }
            foreach (var sub in Directory.GetDirectories(srcDir))
            {
                string name = Path.GetFileName(sub);
                CopyDirectoryMerge(sub, Path.Combine(dstDir, name), overwriteExistingConfig);
            }
        }

        private static int RunHidden(string fileName, string args, int timeoutMs, string workDir = null)
        {
            try
            {
                var psi = new ProcessStartInfo
                {
                    FileName = fileName,
                    Arguments = args,
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    WindowStyle = ProcessWindowStyle.Hidden
                };
                if (!string.IsNullOrEmpty(workDir)) psi.WorkingDirectory = workDir;
                using (var p = Process.Start(psi))
                {
                    if (p == null) return -1;
                    if (!p.WaitForExit(timeoutMs)) { try { p.Kill(); } catch { } return -2; }
                    return p.ExitCode;
                }
            }
            catch { return -1; }
        }
    }
}
