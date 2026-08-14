using System.Collections.ObjectModel;
using System.Xml.Serialization;

namespace ProjectEye.Core.Models.Options
{
    /// <summary>
    /// 行为模型
    /// </summary>
    [XmlRootAttribute("Behavior")]
    public class BehaviorModel
    {
        public const string DefaultRestReminder = "身体健康比工作重要哦～起身活动活动，眺望远处休息休息眼睛吧！";
        public const string PreviousDefaultRestReminder = "身体健康比工作重要哦～请起身活动活动，同时眺望远处休息休息眼睛吧！";
        public const string LegacyDefaultRestAction = "眺望远处固定目标，慢慢眨 10 次眼";

        /// <summary>
        /// 全屏时跳过休息
        /// </summary>
        public bool IsFullScreenBreak { get; set; } = false;
        /// <summary>
        /// 是否启用进程跳过功能
        /// </summary>
        public bool IsBreakProgressList { get; set; } = false;
        /// <summary>
        /// 跳过进程名单
        /// </summary>
        public ObservableCollection<string> BreakProgressList { get; set; } = new ObservableCollection<string>();
        /// <summary>
        /// 是否禁用跳过休息（为true时将不允许跳过而是直接进入休息
        /// </summary>
        public bool IsDisabledSkip { get; set; } = false;
        /// <summary>
        /// 超时未选择时进入休息状态
        /// </summary>
        public bool IsHandleTimeoutRest { get; set; } = true;
        /// <summary>
        /// 提醒中展示的休息提醒和具体休息动作
        /// </summary>
        public string RestAction { get; set; } = DefaultRestReminder;
        /// <summary>
        /// 连续跳过确认阈值，0 表示不确认
        /// </summary>
        public int ConsecutiveSkipThreshold { get; set; } = 2;
        /// <summary>
        /// 是否在提醒中展示今日进度
        /// </summary>
        public bool ShowReminderFeedback { get; set; } = true;
        /// <summary>
        /// 休息结束后是否先由用户确认再开始下一轮
        /// </summary>
        public bool ConfirmBeforeEndingRest { get; set; } = true;

    }
}
