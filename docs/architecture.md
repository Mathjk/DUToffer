# 架构

```text
SchedulePage / AboutPage
          ↓
EventListViewModel
          ↓
EventRepository → 本地快照 / Preferences
          ↓
SchoolEventCollector
          ↓
SchoolApiClient → job.dlut.edu.cn
```

桌面卡片由 EntryFormAbility 只读本机缓存，不启动整批采集。

| 模块（相对于 entry/src/main/ets） | 职责 |
|---|---|
| model/SchoolApiTypes.ets | 原始类型、日期、数值与列表校验 |
| model/SchoolApiClient.ets | POST、分页、重试、取消与请求销毁 |
| model/SchoolEventNormalizer.ets | 文本、时间、公司岗位、参会单位与变化标记 |
| model/SchoolEventCollector.ets | 两路详情并发、降级、窗口、下架及历史保留 |
| model/EventModel.ets | 模型、兼容与序列化 |
| model/EventRepository.ets | 任务合并、超时隔离、原子缓存与偏好 |
| viewmodel/EventListViewModel.ets | 刷新状态、冷却、筛选、收藏与日历业务 |
| views/、utils/ | 页面、卡片、日期地点格式、日历、ICS、配色和隐私跳转 |

先加载缓存或内置空快照及偏好，再自动刷新。前台检查间隔十分钟；手动同步成功后冷却六十秒，返回剩余秒数。各入口共用 Promise 和 vm.isRefreshing，下拉头由组件单独收起。

采集预算两分钟，仓库硬超时一百五十秒；超时后取消请求、隔离采集器、阻止旧结果提交。详情失败保留可用内容并提示数量，列表整体失败保留旧快照。快照先写临时文件再 rename。

收藏、备注和日历标记关联稳定 ID。为兼容旧数据，空宣保留 other:ID。运行数据保存在私有目录，不随源码分发。

接口可能变化，未知类型应明确降级。HTML 清理不是完整 HTML5 解析器。应用关闭后不保证定时采集。
