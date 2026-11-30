using System.Windows;
using static Project1.UI.Controls.Project1UIWindow;

namespace ProjectEye.Models
{
    public class TipModel : UINotifyPropertyChanged
    {
        private bool IsAnimation_;
        /// <summary>
        /// 是否启用动画
        /// </summary>
        public bool IsAnimation
        {
            get
            {
                return IsAnimation_;
            }
            set
            {
                IsAnimation_ = value;
                OnPropertyChanged();
            }
        }

        private string TipContent_;
        /// <summary>
        /// 提醒文本
        /// </summary>
        public string TipContent
        {
            get { return TipContent_; }
            set
            {
                TipContent_ = value;
                OnPropertyChanged();
            }
        }
        private int CountDown_ = 20;
        /// <summary>
        /// 倒计时
        /// </summary>
        public int COUNTDOWN
        {
            get { return CountDown_; }
            set
            {
                CountDown_ = value;
                OnPropertyChanged();
            }
        }

        private Visibility CountDownVisibility_ = Visibility.Hidden;
        /// <summary>
        /// 倒计时文本可视状态
        /// </summary>
        public Visibility CountDownVisibility
        {
            get { return CountDownVisibility_; }
            set
            {
                CountDownVisibility_ = value;
                OnPropertyChanged("CountDownVisibility");
            }
        }

        private Visibility TakeButtonVisibility_ = Visibility.Visible;
        /// <summary>
        /// 休息按钮可视状态
        /// </summary>
        public Visibility TakeButtonVisibility
        {
            get { return TakeButtonVisibility_; }
            set
            {
                TakeButtonVisibility_ = value;
                OnPropertyChanged("TakeButtonVisibility");
            }
        }

        private Visibility RestFinishedVisibility_ = Visibility.Hidden;
        /// <summary>
        /// 休息完成确认面板可视状态
        /// </summary>
        public Visibility RestFinishedVisibility
        {
            get { return RestFinishedVisibility_; }
            set
            {
                RestFinishedVisibility_ = value;
                OnPropertyChanged("RestFinishedVisibility");
            }
        }

        private Visibility ReminderVisibility_ = Visibility.Visible;
        /// <summary>
        /// 提醒和休息倒计时图层可视状态。
        /// </summary>
        public Visibility ReminderVisibility
        {
            get { return ReminderVisibility_; }
            set
            {
                ReminderVisibility_ = value;
                OnPropertyChanged("ReminderVisibility");
            }
        }

        private string RestFinishedTitle_;
        /// <summary>
        /// 休息完成标题
        /// </summary>
        public string RestFinishedTitle
        {
            get { return RestFinishedTitle_; }
            set
            {
                RestFinishedTitle_ = value;
                OnPropertyChanged();
            }
        }

        private string RestFinishedAction_;
        /// <summary>
        /// 休息完成确认按钮文字
        /// </summary>
        public string RestFinishedAction
        {
            get { return RestFinishedAction_; }
            set
            {
                RestFinishedAction_ = value;
                OnPropertyChanged();
            }
        }

        private string T_;
        /// <summary>
        /// 提醒间隔（分钟）
        /// </summary>
        public string T
        {
            get
            {
                return T_;
            }
            set
            {
                T_ = value;
                OnPropertyChanged();
            }
        }
        private string TIME_;
        /// <summary>
        /// 当前时间
        /// </summary>
        public string TIME
        {
            get
            {
                return TIME_;
            }
            set
            {
                TIME_ = value;
                OnPropertyChanged();
            }
        }
        private string Y_;
        /// <summary>
        /// 当前时间年
        /// </summary>
        public string Y
        {
            get
            {
                return Y_;
            }
            set
            {
                Y_ = value;
                OnPropertyChanged();
            }
        }
        private string M_;
        /// <summary>
        /// 当前时间月
        /// </summary>
        public string M
        {
            get
            {
                return M_;
            }
            set
            {
                M_ = value;
                OnPropertyChanged();
            }
        }
        private string D_;
        /// <summary>
        /// 当前时间日
        /// </summary>
        public string D
        {
            get
            {
                return D_;
            }
            set
            {
                D_ = value;
                OnPropertyChanged();
            }
        }
        private string H_;
        /// <summary>
        /// 当前时间小时
        /// </summary>
        public string H
        {
            get
            {
                return H_;
            }
            set
            {
                H_ = value;
                OnPropertyChanged();
            }
        }
        private string MINUTES_;
        /// <summary>
        /// 当前时间：分
        /// </summary>
        public string MINUTES
        {
            get
            {
                return MINUTES_;
            }
            set
            {
                MINUTES_ = value;
                OnPropertyChanged();
            }
        }
        private string TWT_;
        /// <summary>
        /// 今日用眼总时长
        /// </summary>
        public string TWT
        {
            get
            {
                return TWT_;
            }
            set
            {
                TWT_ = value;
                OnPropertyChanged();
            }
        }
        private string TRT_;
        /// <summary>
        /// 今日休息总时长
        /// </summary>
        public string TRT
        {
            get
            {
                return TRT_;
            }
            set
            {
                TRT_ = value;
                OnPropertyChanged();
            }
        }
        private string TSC_;
        /// <summary>
        /// 今日跳过次数
        /// </summary>
        public string TSC
        {
            get
            {
                return TSC_;
            }
            set
            {
                TSC_ = value;
                OnPropertyChanged();
            }
        }
        private string TBC_;
        /// <summary>
        /// 今日已完成休息次数
        /// </summary>
        public string TBC
        {
            get
            {
                return TBC_;
            }
            set
            {
                TBC_ = value;
                OnPropertyChanged();
            }
        }
        private string RAC_;
        /// <summary>
        /// 休息提醒和具体休息动作
        /// </summary>
        public string RAC
        {
            get
            {
                return RAC_;
            }
            set
            {
                RAC_ = value;
                OnPropertyChanged();
            }
        }
        private string Feedback_;
        /// <summary>
        /// 提醒界面底部即时反馈文本
        /// </summary>
        public string Feedback
        {
            get
            {
                return Feedback_;
            }
            set
            {
                Feedback_ = value;
                OnPropertyChanged();
            }
        }

        private string SnoozeStatus_;
        private string WorkStatus_;
        public string WorkStatus
        {
            get { return WorkStatus_; }
            set { WorkStatus_ = value; OnPropertyChanged(); }
        }
        /// <summary>
        /// 本轮休息提醒累计延后时间。
        /// </summary>
        public string SnoozeStatus
        {
            get
            {
                return SnoozeStatus_;
            }
            set
            {
                SnoozeStatus_ = value;
                OnPropertyChanged();
            }
        }

        private AnimationType WindowAnimationType_;
        /// <summary>
        /// 窗口动画类型
        /// </summary>
        public AnimationType WindowAnimationType
        {
            get
            {
                return WindowAnimationType_;
            }
            set
            {
                WindowAnimationType_ = value;
                OnPropertyChanged();
            }
        }

        private bool IsThruWindow_;
        /// <summary>
        /// 是否启用窗口鼠标穿透
        /// </summary>
        public bool IsThruWindow
        {
            get
            {
                return IsThruWindow_;
            }
            set
            {
                IsThruWindow_ = value;
                OnPropertyChanged();
            }
        }
    }
}
