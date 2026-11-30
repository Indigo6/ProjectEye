using Newtonsoft.Json;
using Project1.UI.Controls;
using Project1.UI.Controls.Models;
using Project1.UI.Cores;
using ProjectEye.Core;
using ProjectEye.Core.Service;
using ProjectEye.Models;
using ProjectEye.Models.UI;
using System;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Data;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using WpfAnimatedGif;

namespace ProjectEye.ViewModels
{
    public class TipViewModel : TipModel, IViewModel
    {
        public string ScreenName { get; set; }
        public Window WindowInstance { get; set; }

        /// <summary>
        /// 休息命令
        /// </summary>
        public Command resetCommand { get; set; }
        /// <summary>
        /// 跳过命令
        /// </summary>
        public Command busyCommand { get; set; }
        /// <summary>
        /// 休息完成后继续下一轮
        /// </summary>
        public Command completeRestCommand { get; set; }
        /// <summary>
        /// 一分钟后再次提醒命令
        /// </summary>
        public Command snoozeRestCommand { get; set; }

        private readonly RestService reset;
        private readonly SoundService sound;
        private readonly ConfigService config;
        private readonly StatisticService statistic;
        private readonly MainService main;
        private readonly KeyboardShortcutsService keyboardShortcuts;
        private readonly PreAlertService preAlert;
        private readonly ThemeService theme;
        private int consecutiveSkipCount;
        private bool shouldCountCurrentRest;
        private bool isCompletingRest;
        private bool restInterruptedByAway;
        private bool restFinishedInterruptedByAway;
        private bool resumingFromAway;
        private int snoozedMinutes;

        public event ViewModelEventHandler ChangedEvent;

        public TipViewModel(RestService reset,
            SoundService sound,
            ConfigService config,
            StatisticService statistic,
            MainService main,
            App app,
            KeyboardShortcutsService keyboardShortcuts,
            PreAlertService preAlert,
            ThemeService theme)
        {
            this.reset = reset;
            this.reset.TimeChanged += new RestEventHandler(timeChanged);
            this.reset.RestCompleted += new RestEventHandler(resetCompleted);

            this.sound = sound;
            this.config = config;
            this.config.Changed += config_Changed;


            resetCommand = new Command(new Action<object>(resetCommand_action));
            busyCommand = new Command(new Action<object>(busyCommand_action));
            completeRestCommand = new Command(new Action<object>(completeRestCommand_action));
            snoozeRestCommand = new Command(new Action<object>(snoozeRestCommand_action));

            this.statistic = statistic;

            this.main = main;
            this.keyboardShortcuts = keyboardShortcuts;
            this.preAlert = preAlert;
            this.theme = theme;
            theme.OnChangedTheme += Theme_OnChangedTheme;
            ChangedEvent += TipViewModel_ChangedEvent;
            main.OnHandleTimeout += Main_OnHandleTimeout;
            main.OnLeaveEvent += Main_OnLeave;
            main.OnStart += Main_OnStart;
            main.OnRestMarked += (sender, args) => { Init(); ResetSnooze(); };
            LoadConfig();

        }

        private void Main_OnHandleTimeout(object service, int msg)
        {
            if (config.options.Behavior.IsHandleTimeoutRest)
            {
                //  进入休息状态
                StartRest(true);
            }
            else
            {
                //关闭窗口
                WindowManager.Hide("TipWindow");
                //进入离开状态
                main.OnLeave();
            }
        }

        private void Main_OnLeave(object service, int msg)
        {
            shouldCountCurrentRest = false;
            if (CountDownVisibility == Visibility.Visible)
            {
                restInterruptedByAway = true;
                reset.Pause();
                return;
            }
            if (RestFinishedVisibility == Visibility.Visible)
            {
                restInterruptedByAway = true;
                restFinishedInterruptedByAway = true;
                return;
            }
            reset.Abort();
            Init();
        }

        private void Main_OnStart(object service, int msg)
        {
            if (!restInterruptedByAway)
            {
                return;
            }
            restInterruptedByAway = false;
            if (restFinishedInterruptedByAway)
            {
                restFinishedInterruptedByAway = false;
                IsThruWindow = false;
                resumingFromAway = true;
                WindowManager.Show("TipWindow");
                resumingFromAway = false;
                ShowRestFinished();
                return;
            }
            resumingFromAway = true;
            WindowManager.Show("TipWindow");
            resumingFromAway = false;
            reset.Resume();
        }

        private void Theme_OnChangedTheme(string OldThemeName, string NewThemeName)
        {
            CreateUI();
        }

        private void TipViewModel_ChangedEvent()
        {
            CreateUI();
            //WindowInstance.Activated += WindowInstance_Activated;
            WindowInstance.KeyUp += WindowInstance_KeyUp;
            (WindowInstance as Project1UIWindow).OnWShow += TipViewModel_OnWShow;
        }

        private void TipViewModel_OnWShow(object sender, EventArgs e)
        {
            if (resumingFromAway)
            {
                return;
            }
            UpdateVariable();
            var known = main.KnownWorkTime;
            var unknown = main.UnconfirmedTime;
            var lastRest = main.LastConfirmedRest.HasValue
                ? main.LastConfirmedRest.Value.ToString("g")
                : (Application.Current.TryFindResource("Lang_NoRestRecord") as string ?? "尚无记录");
            WorkStatus = string.Format(Application.Current.TryFindResource("Lang_WorkStatus") as string
                ?? "上次休息：{0}；已记录工作 {1} 小时 {2} 分钟；未确认 {3} 小时 {4} 分钟",
                lastRest, (int)known.TotalHours, known.Minutes, (int)unknown.TotalHours, unknown.Minutes)
                + string.Format(Application.Current.TryFindResource("Lang_RecommendedRest") as string
                    ?? "；本次建议休息 {0} 秒", main.RecommendedRestSeconds);
            if (!config.options.Style.IsThruTipWindow)
            {
                WindowInstance.Focus();
            }
            HandleAutoAction();
        }

        private void WindowInstance_KeyUp(object sender, KeyEventArgs e)
        {
            //处理执行快捷键命令
            keyboardShortcuts.Execute(e);
        }

        private void WindowInstance_Activated(object sender, EventArgs e)
        {
            //UpdateVariable();
            //var window = sender as Window;
            //window.Focus();
            //HandleAutoAction();
        }

        private void UpdateVariable()
        {
            try
            {
                COUNTDOWN = main.RecommendedRestSeconds;
                //提醒间隔变量
                T = config.options.General.WarnTime.ToString();
                //当前时间
                TIME = DateTime.Now.ToString();
                //年
                Y = DateTime.Now.ToString("yyyy");
                //月
                M = DateTime.Now.ToString("MM");
                //日
                D = DateTime.Now.ToString("dd");
                //时
                H = DateTime.Now.ToString("HH");
                //分
                MINUTES = DateTime.Now.ToString("mm");
                //今日用眼时长
                TWT = statistic.GetTodayData().WorkingTime.ToString();
                //今日休息时长
                TRT = statistic.GetTodayData().ResetTime.ToString();
                //今日跳过次数
                TSC = statistic.GetTodayData().SkipCount.ToString();
                //今日已完成休息次数
                TBC = statistic.GetTodayData().CompletedBreaks.ToString();
                //休息提醒和具体休息动作
                var defaultRestAction = Application.Current.TryFindResource("Lang_DefaultRestAction") as string
                    ?? "身体健康比工作重要哦～起身活动活动，眺望远处休息休息眼睛吧！";
                RAC = string.IsNullOrWhiteSpace(config.options.Behavior.RestAction)
                    ? defaultRestAction
                    : config.options.Behavior.RestAction;
                //提醒界面即时反馈
                var feedbackTemplate = Application.Current.TryFindResource("Lang_ReminderFeedback") as string
                    ?? "今日已完成 {0} 次休息，已跳过 {1} 次";
                Feedback = string.Format(
                    feedbackTemplate,
                    statistic.GetTodayData().CompletedBreaks,
                    statistic.GetTodayData().SkipCount);
                RestFinishedTitle = Application.Current.TryFindResource("Lang_RestFinishedTitle") as string
                    ?? "休息完成";
                RestFinishedAction = Application.Current.TryFindResource("Lang_RestFinishedAction") as string
                    ?? "休息完成，开始下一轮";
            }
            catch (Exception ex)
            {
                LogHelper.Error("UpdateVariable Fail,Exception message:" + ex.Message);
            }
        }
        private void CreateUI()
        {
            var container = new Grid();
            var backgroundLayer = new Grid();
            var reminderLayer = new Grid();
            BindingOperations.SetBinding(reminderLayer, UIElement.VisibilityProperty, new Binding()
            {
                Source = this,
                Path = new PropertyPath("ReminderVisibility"),
                Mode = BindingMode.OneWay,
                UpdateSourceTrigger = UpdateSourceTrigger.PropertyChanged
            });
            container.Children.Add(backgroundLayer);
            container.Children.Add(reminderLayer);
            string uiFilePath = $"UI\\{config.options.Style.Theme.ThemeName}_{ScreenName}.json";
            var data = JsonConvert.DeserializeObject<UIDesignModel>(FileHelper.Read(uiFilePath));
            if (data == null)
            {
                data = theme.GetCreateDefaultTipWindowUI(config.options.Style.Theme.ThemeName, ScreenName);

                FileHelper.Write(uiFilePath, JsonConvert.SerializeObject(data));
            }
            else if (MigrateLegacyTipUI(data, config.options.Style.TipContent))
            {
                try
                {
                    FileHelper.Write(uiFilePath, JsonConvert.SerializeObject(data));
                }
                catch
                {
                    // UI 目录只读时仍用迁移后的内存布局渲染。
                }
            }
            var containerBG = new Border();
            containerBG.Width = Double.NaN;
            containerBG.Height = Double.NaN;
            containerBG.SetValue(Grid.ZIndexProperty, -1);
            containerBG.Background = data.ContainerAttr.Background;
            containerBG.Opacity = data.ContainerAttr.Opacity;
            backgroundLayer.Children.Add(containerBG);
            foreach (var element in data.Elements)
            {
                var ttf = new TranslateTransform()
                {
                    X = element.X,
                    Y = element.Y
                };
                switch (element.Type)
                {
                    case Project1.UI.Controls.Enums.DesignItemType.Text:
                        var textElement = CreateTextElemenet(element);
                        textElement.RenderTransform = ttf;
                        reminderLayer.Children.Add(textElement);
                        break;
                    case Project1.UI.Controls.Enums.DesignItemType.Button:
                        if (element.Command == "rest" || element.Command == "break")
                        {
                            break;
                        }
                        var buttonElement = CreateButtonElement(element);
                        buttonElement.RenderTransform = ttf;
                        reminderLayer.Children.Add(buttonElement);
                        break;
                    case Project1.UI.Controls.Enums.DesignItemType.Image:
                        var imageElement = new Image();
                        imageElement.HorizontalAlignment = HorizontalAlignment.Left;
                        imageElement.VerticalAlignment = VerticalAlignment.Top;
                        imageElement.RenderTransform = ttf;
                        imageElement.Width = element.Width;
                        imageElement.Height = element.Height;
                        imageElement.Opacity = element.Opacity;
                        imageElement.Stretch = Stretch.UniformToFill;


                        try
                        {
                            var image = new BitmapImage();
                            image.BeginInit();
                            image.UriSource = new Uri(element.Image, UriKind.RelativeOrAbsolute);
                            image.EndInit();
                            ImageBehavior.SetAnimatedSource(imageElement, image);
                        }
                        catch
                        {
                            imageElement.Source = BitmapImager.Load("pack://application:,,,/Project1.UI;component/Assets/Images/sunglasses.png");

                        }

                        //var imageElement = new Image();
                        //imageElement.HorizontalAlignment = HorizontalAlignment.Left;
                        //imageElement.VerticalAlignment = VerticalAlignment.Top;
                        //imageElement.RenderTransform = ttf;
                        //imageElement.Width = element.Width;
                        //imageElement.Height = element.Height;
                        //imageElement.Opacity = element.Opacity;
                        //imageElement.Stretch = Stretch.Fill;
                        //try
                        //{
                        //    //imageElement.Source = new BitmapImage(new Uri(element.Image, UriKind.RelativeOrAbsolute));
                        //    imageElement.Source = BitmapImager.Load(element.Image);

                        //}
                        //catch
                        //{
                        //    imageElement.Source = BitmapImager.Load("pack://application:,,,/Project1.UI;component/Assets/Images/sunglasses.png");
                        //    //imageElement.Source = new BitmapImage(new Uri("pack://application:,,,/Project1.UI;component/Assets/Images/sunglasses.png", UriKind.RelativeOrAbsolute));
                        //}
                        backgroundLayer.Children.Add(imageElement);
                        break;
                }
            }


            if (config.options.Behavior.ShowReminderFeedback)
            {
                CreateReminderFeedback(reminderLayer);
            }
            CreateActionPanel(reminderLayer);
            CreateRestFinishedPanel(container);

            WindowInstance.Content = container;
        }

        private bool MigrateLegacyTipUI(UIDesignModel data, string tipContent)
        {
            if (data?.Elements == null)
            {
                return false;
            }
            var changed = false;
            foreach (var element in data.Elements)
            {
                if (element.Type == Project1.UI.Controls.Enums.DesignItemType.Text &&
                    (element.Text == "您已持续用眼{t}分钟，休息一会吧！{rac}" ||
                     element.Text == "您已持续用眼{t}分钟，休息一会吧！请将注意力集中在至少6米远的地方20秒！"))
                {
                    element.Text = string.IsNullOrWhiteSpace(tipContent) ? "{rac}" : tipContent;
                    element.Width = 760;
                    element.Height = 90;
                    element.TextAlignment = 1;
                    changed = true;
                }
            }
            return changed;
        }

        private void CreateReminderFeedback(Grid container)
        {
            var feedback = new TextBlock
            {
                FontSize = 20,
                FontWeight = FontWeights.SemiBold,
                Foreground = Project1UIColor.Get(
                    config.options.Style.Theme.ThemeName == "Dark" ? "#D9D9D9" : "#45435b"),
                TextWrapping = TextWrapping.Wrap,
                TextAlignment = TextAlignment.Center,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Bottom,
                Margin = new Thickness(40, 0, 40, 20),
                MaxWidth = 760
            };
            BindingOperations.SetBinding(feedback, TextBlock.TextProperty, new Binding()
            {
                Source = this,
                Path = new PropertyPath("Feedback"),
                Mode = BindingMode.OneWay,
                UpdateSourceTrigger = UpdateSourceTrigger.PropertyChanged
            });
            container.Children.Add(feedback);
        }

        private void CreateRestFinishedPanel(Grid container)
        {
            var overlay = new StackPanel
            {
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center,
                MaxWidth = 760
            };
            var title = new TextBlock
            {
                FontSize = 30,
                FontWeight = FontWeights.SemiBold,
                TextAlignment = TextAlignment.Center,
                HorizontalAlignment = HorizontalAlignment.Center,
                TextWrapping = TextWrapping.Wrap
            };
            BindingOperations.SetBinding(title, TextBlock.TextProperty, new Binding()
            {
                Source = this,
                Path = new PropertyPath("RestFinishedTitle"),
                Mode = BindingMode.OneWay,
                UpdateSourceTrigger = UpdateSourceTrigger.PropertyChanged
            });

            var button = new Project1UIButton
            {
                Width = 280,
                Height = 56,
                FontSize = 17,
                Cursor = Cursors.Hand,
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 16, 0, 0)
            };
            if (WindowInstance.TryFindResource("tip_yes") is Style style)
            {
                button.Style = style;
            }
            button.Command = completeRestCommand;
            BindingOperations.SetBinding(button, Button.ContentProperty, new Binding()
            {
                Source = this,
                Path = new PropertyPath("RestFinishedAction"),
                Mode = BindingMode.OneWay,
                UpdateSourceTrigger = UpdateSourceTrigger.PropertyChanged
            });
            BindingOperations.SetBinding(overlay, UIElement.VisibilityProperty, new Binding()
            {
                Source = this,
                Path = new PropertyPath("RestFinishedVisibility"),
                Mode = BindingMode.OneWay,
                UpdateSourceTrigger = UpdateSourceTrigger.PropertyChanged
            });

            overlay.Children.Add(title);
            overlay.Children.Add(button);
            container.Children.Add(overlay);
        }

        private void CreateActionPanel(Grid container)
        {
            var restButton = new Project1UIButton
            {
                Width = 110,
                Height = 45,
                FontSize = 14,
                Cursor = Cursors.Hand,
                HorizontalAlignment = HorizontalAlignment.Center,
                Content = Application.Current.TryFindResource("Lang_Startthebreak") as string
                    ?? "好的",
                Command = resetCommand
            };
            if (WindowInstance.TryFindResource("tip_yes") is Style restStyle)
            {
                restButton.Style = restStyle;
            }
            var actions = new WrapPanel { HorizontalAlignment = HorizontalAlignment.Center };
            actions.Children.Add(restButton);
            foreach (int minutes in new[] { 1, 5, 15, 30 })
            {
                var button = new Project1UIButton
                {
                    Width = 88, Height = 45, FontSize = 13,
                    Margin = new Thickness(8, 0, 0, 0), Cursor = Cursors.Hand,
                    Content = string.Format(Application.Current.TryFindResource("Lang_SnoozeMinutes") as string ?? "{0}分钟后", minutes),
                    Command = snoozeRestCommand, CommandParameter = minutes
                };
                if (WindowInstance.TryFindResource("basic") is Style style) button.Style = style;
                actions.Children.Add(button);
            }
            var work = new TextBlock { FontSize = 14, TextAlignment = TextAlignment.Center,
                TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 0, 0, 8) };
            BindingOperations.SetBinding(work, TextBlock.TextProperty, new Binding("WorkStatus") { Source = this });
            if (!config.options.Behavior.IsDisabledSkip)
            {
                var skipButton = new Project1UIButton
                {
                    Width = 110,
                    Height = 45,
                    FontSize = 14,
                    Cursor = Cursors.Hand,
                    HorizontalAlignment = HorizontalAlignment.Center,
                    Content = Application.Current.TryFindResource("Lang_MainSkipRest") as string
                        ?? "暂时不",
                    Command = busyCommand,
                    Margin = new Thickness(10, 0, 0, 0)
                };
                if (WindowInstance.TryFindResource("basic") is Style skipStyle)
                {
                    skipButton.Style = skipStyle;
                }
                actions.Children.Add(skipButton);
            }
            var status = new TextBlock
            {
                FontSize = 14,
                TextAlignment = TextAlignment.Center,
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 8, 0, 0)
            };
            BindingOperations.SetBinding(status, TextBlock.TextProperty, new Binding()
            {
                Source = this,
                Path = new PropertyPath("SnoozeStatus"),
                Mode = BindingMode.OneWay,
                UpdateSourceTrigger = UpdateSourceTrigger.PropertyChanged
            });
            var panel = new StackPanel
            {
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Bottom,
                Margin = new Thickness(20, 0, 20, 64)
            };
            BindingOperations.SetBinding(panel, UIElement.VisibilityProperty, new Binding()
            {
                Source = this,
                Path = new PropertyPath("TakeButtonVisibility"),
                Mode = BindingMode.OneWay,
                UpdateSourceTrigger = UpdateSourceTrigger.PropertyChanged
            });
            panel.Children.Add(work);
            panel.Children.Add(actions);
            panel.Children.Add(status);
            container.Children.Add(panel);
        }

        private Project1UIButton CreateButtonElement(ElementModel element)
        {
            var button = new Project1UIButton();
            button.HorizontalAlignment = HorizontalAlignment.Left;
            button.VerticalAlignment = VerticalAlignment.Top;
            button.Width = element.Width;
            button.Height = element.Height;
            button.FontSize = element.FontSize;
            button.Opacity = element.Opacity;
            button.FontWeight = element.IsTextBold ? FontWeights.Bold : FontWeights.Normal;
            if (element.Style != null)
            {
                var res = WindowInstance.TryFindResource(element.Style);
                if (res != null)
                {
                    button.Style = res as Style;
                }
                else
                {
                    res = WindowInstance.TryFindResource("default");
                    if (res != null)
                    {
                        button.Style = res as Style;
                    }
                }
            }

            button.Content = element.Text;
            var binding = new Binding();
            binding.Source = this;
            binding.Mode = BindingMode.OneWay;
            binding.UpdateSourceTrigger = UpdateSourceTrigger.PropertyChanged;
            binding.Path = new PropertyPath("TakeButtonVisibility");

            switch (element.Command)
            {
                case "rest":
                    button.Command = resetCommand;
                    BindingOperations.SetBinding(button, Button.VisibilityProperty, binding);
                    break;
                case "break":
                    button.Command = busyCommand;
                    BindingOperations.SetBinding(button, Button.VisibilityProperty, binding);
                    break;
            }

            return button;
        }
        private TextBlock CreateTextElemenet(ElementModel element)
        {
            var textBlock = new TextBlock();
            textBlock.HorizontalAlignment = HorizontalAlignment.Left;
            textBlock.VerticalAlignment = VerticalAlignment.Top;
            textBlock.Width = element.Width;
            textBlock.Height = element.Height;
            textBlock.Opacity = element.Opacity;
            textBlock.FontSize = element.FontSize;
            textBlock.FontWeight = element.IsTextBold ? FontWeights.Bold : FontWeights.Normal;
            textBlock.Foreground = element.TextColor;
            textBlock.TextWrapping = TextWrapping.Wrap;
            TextAlignment textAlignment = TextAlignment.Left;
            switch (element.TextAlignment)
            {
                case 0:
                    textAlignment = TextAlignment.Left;
                    break;
                case 1:
                    textAlignment = TextAlignment.Center;
                    break;
                case 2:
                    textAlignment = TextAlignment.Right;
                    break;
            }
            textBlock.TextAlignment = textAlignment;
            if (!Regex.IsMatch(element.Text, @"\{(.*?)\}"))
            {
                textBlock.Text = element.Text;
            }
            else
            {
                if (Regex.IsMatch(element.Text, @"\{countdown\}"))
                {
                    //带有倒计时变量
                    BindingOperations.SetBinding(textBlock, TextBlock.VisibilityProperty, new Binding()
                    {
                        Source = this,
                        Path = new PropertyPath("CountDownVisibility"),
                        Mode = BindingMode.OneWay,
                        UpdateSourceTrigger = UpdateSourceTrigger.PropertyChanged
                    });
                }
                //带有变量的文本
                var ms = Regex.Matches(element.Text, @"\{(.*?)\}");
                int startIndex = 0;
                for (int i = 0; i < ms.Count; i++)
                {
                    var item = ms[i];
                    string text = string.Empty;
                    if (startIndex != item.Index)
                    {
                        text = element.Text.Substring(startIndex, item.Index - startIndex);
                    }
                    startIndex = startIndex + text.Length + item.Value.Length;
                    if (text != string.Empty)
                    {
                        textBlock.Inlines.Add(text);
                    }
                    var variable = new Run();
                    string matchVariable = item.Value.Replace("{", "").Replace("}", "");
                    BindingOperations.SetBinding(variable, Run.TextProperty, new Binding()
                    {
                        Source = this,
                        Path = new PropertyPath(matchVariable.ToUpper()),
                        Mode = BindingMode.OneWay,
                        UpdateSourceTrigger = UpdateSourceTrigger.PropertyChanged

                    });
                    textBlock.Inlines.Add(variable);
                    if (i == ms.Count - 1)
                    {
                        //最后一个
                        textBlock.Inlines.Add(element.Text.Substring(startIndex));
                    }
                }

            }
            return textBlock;
        }


        //加载配置
        private void LoadConfig()
        {
            //创建快捷键命令
            if (!string.IsNullOrEmpty(config.options.KeyboardShortcuts.Reset))
            {
                keyboardShortcuts.Set(config.options.KeyboardShortcuts.Reset, resetCommand);
            }
            if (!string.IsNullOrEmpty(config.options.KeyboardShortcuts.NoReset))
            {
                keyboardShortcuts.Set(config.options.KeyboardShortcuts.NoReset, busyCommand);
            }
            //动画开关
            IsAnimation = config.options.Style.IsAnimation;

            //动画类型
            WindowAnimationType = config.options.Style.TipWindowAnimation.AnimationType;

            //鼠标穿透
            IsThruWindow = config.options.Style.IsThruTipWindow;

        }

        //配置文件被修改时
        private void config_Changed(object sender, EventArgs e)
        {
            LoadConfig();
            if (WindowInstance != null)
            {
                CreateUI();
            }
        }

        private void resetCompleted(object sender, int timed)
        {
            //休息结束
            consecutiveSkipCount = 0;
            Init();
            isCompletingRest = false;
            //播放提示音
            if (config.options.General.Sound)
            {
                sound.Play();
            }
            if (config.options.General.Data && shouldCountCurrentRest)
            {
                statistic.Add(StatisticType.CompletedBreaks, 1);
            }
            //重启计时
            main.ReStart();
            shouldCountCurrentRest = true;
        }

        private void Init()
        {
            restInterruptedByAway = false;
            restFinishedInterruptedByAway = false;
            resumingFromAway = false;
            COUNTDOWN = main.RecommendedRestSeconds;
            CountDownVisibility = System.Windows.Visibility.Hidden;
            TakeButtonVisibility = System.Windows.Visibility.Visible;
            RestFinishedVisibility = System.Windows.Visibility.Hidden;
            ReminderVisibility = System.Windows.Visibility.Visible;
            IsThruWindow = config.options.Style.IsThruTipWindow;
        }

        private void resetCommand_action(object obj)
        {
            StartRest(false);
        }

        private void StartRest(bool automatic)
        {
            ResetSnooze();
            restInterruptedByAway = false;
            restFinishedInterruptedByAway = false;
            resumingFromAway = false;
            isCompletingRest = false;
            shouldCountCurrentRest = !automatic || !main.IsUserLeave();
            consecutiveSkipCount = 0;
            IsThruWindow = config.options.Style.IsThruTipWindow;
            main.StopBusyListener();
            CountDownVisibility = System.Windows.Visibility.Visible;
            TakeButtonVisibility = System.Windows.Visibility.Hidden;
            RestFinishedVisibility = System.Windows.Visibility.Hidden;
            ReminderVisibility = System.Windows.Visibility.Visible;
            reset.Start();
            COUNTDOWN = reset.DurationSeconds;
            main.BeginRest();
            if (config.options.General.Data)
            {
                statistic.Add(StatisticType.ResetTime, reset.DurationSeconds);
            }
        }
        private void busyCommand_action(object obj)
        {
            if (config.options.Behavior.ConsecutiveSkipThreshold > 0 &&
                consecutiveSkipCount + 1 >= config.options.Behavior.ConsecutiveSkipThreshold)
            {
                var today = statistic.GetTodayData();
                var message = string.Format(
                    Application.Current.TryFindResource("Lang_SkipConfirmationMessage") as string
                        ?? "今日已完成休息 {0} 次，已跳过 {1} 次。连续跳过可能让护眼提醒失效。",
                    today.CompletedBreaks,
                    today.SkipCount);
                var result = MessageBox.Show(
                    message,
                    Application.Current.TryFindResource("Lang_SkipConfirmationTitle") as string
                        ?? "确定要连续跳过吗？",
                    MessageBoxButton.YesNo,
                    MessageBoxImage.Warning);
                if (result != MessageBoxResult.Yes)
                {
                    return;
                }
            }
            consecutiveSkipCount++;
            ResetSnooze();
            main.StopBusyListener();
            main.ReStart();
            WindowManager.Hide("TipWindow");
            if (config.options.General.Data)
            {
                statistic.Add(StatisticType.SkipCount, 1);
            }
        }

        private void completeRestCommand_action(object obj)
        {
            CompleteRest();
        }

        private void snoozeRestCommand_action(object obj)
        {
            int minutes = obj is int ? (int)obj : 15;
            snoozedMinutes += minutes;
            var template = Application.Current.TryFindResource("Lang_SnoozeStatus") as string
                ?? "本次已延后 {0} 分钟";
            SnoozeStatus = string.Format(template, snoozedMinutes);
            main.SnoozeRest(minutes);
        }

        private void ResetSnooze()
        {
            snoozedMinutes = 0;
            SnoozeStatus = string.Empty;
        }

        private void ShowRestFinished()
        {
            if (isCompletingRest)
            {
                return;
            }
            CountDownVisibility = System.Windows.Visibility.Hidden;
            TakeButtonVisibility = System.Windows.Visibility.Hidden;
            RestFinishedVisibility = System.Windows.Visibility.Visible;
            ReminderVisibility = System.Windows.Visibility.Hidden;
            IsThruWindow = false;
            WindowInstance?.Activate();
            WindowInstance?.Focus();
        }

        private void CompleteRest()
        {
            if (isCompletingRest)
            {
                return;
            }
            isCompletingRest = true;
            main.ConfirmRest();
            WindowManager.Hide("TipWindow");
            reset.ConfirmRestCompleted();
        }

        private void timeChanged(object sender, int timed)
        {
            COUNTDOWN = timed;
            if (timed != 0)
            {
                return;
            }
            if (config.options.Behavior.ConfirmBeforeEndingRest)
            {
                ShowRestFinished();
            }
            else
            {
                CompleteRest();
            }
        }

        ///// <summary>
        ///// 窗口监听
        ///// </summary>
        //private void WindowsListener()
        //{
        //    var windows = WindowManager.GetWindows("TipWindow");
        //    foreach (var window in windows)
        //    {
        //        window.Activated += Window_Activated;
        //        window.KeyDown += Window_KeyDown;
        //    }
        //}




        /// <summary>
        /// 处理自动操作
        /// </summary>
        private void HandleAutoAction()
        {
            //询问
            if (!config.options.Style.IsTipAsk)
            {
                //进入休息
                StartRest(true);
                return;
            }
            //预提醒
            if (config.options.Style.IsPreAlert)
            {
                if (preAlert.PreAlertAction == PreAlertAction.Goto)
                {
                    //进入休息
                    StartRest(true);
                    return;
                }
            }
        }

        public void OnChanged()
        {
            ChangedEvent?.Invoke();
        }
    }
}
