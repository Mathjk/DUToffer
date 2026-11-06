# 数据接口

基础地址 `https://job.dlut.edu.cn`。以下是当前识别的网页业务接口，不代表学校向第三方承诺稳定开放。均为 POST，类型 `application/x-www-form-urlencoded; charset=UTF-8`。

| 用途 | 路径 | 参数 |
|---|---|---|
| 列表 | /f/recruitmentFair/ajax_timeline | pageNo、pageSize、fairDate、title |
| 宣讲会与空宣 | /f/recruitmentFair/ajax_show | recruitmentFairId |
| 组团招聘 | /f/bilateralchosefairGroup/ajax_show | bilateralchosefairGroupId |
| 双选会 | /f/bilateralchosefair/ajax_show | bilateralchosefairId |

列表要求 state=1，并核对 data 中 count、totalPage、pageNo 和 list。缺页、重复 ID、计数变化和非法日期不能视为完整列表。详情位于对应 object 字段。

每页一百条，最多五十页作为防御上限；详情并发二，单请求最多三次尝试；429 停止后续请求。实际频率需按数据方要求调整。

快照 schemaVersion=1，包含窗口、来源、同步状态、失败数和 events。详情失败标记 stale 或 unavailable，不伪造时间；完整列表成功后才能标记 missing。下架记录保留历史用途，但不进入未来卡片或收藏日历的批量目标。

仓库不分发招聘快照和联系人名单，测试仅使用合成数据。
