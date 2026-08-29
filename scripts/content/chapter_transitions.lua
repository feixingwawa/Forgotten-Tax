-- FR-12 章节间城市过场：内容层表现配置（PRD V2.0 §5.2 transition_panorama 字段组）
-- 纯表现层消费者：本文件不注册任何 state_id / event_id，节点 ID 仅在此声明
return {
    chapters = {
        {
            id = "CH01",
            title = "CH01 记忆黑市",
            caption = "雨夜的记忆交易刚刚封卷，未潮港的潮水退向下一章。",
            node = { u = 0.18, v = 0.62 },
        },
        {
            id = "CH02",
            title = "CH02 补夜号",
            caption = "拍卖前厅的白帆在雾里亮着，账册与录音都还等在甲板下。",
            node = { u = 0.46, v = 0.55 },
        },
        {
            id = "CH03",
            title = "CH03 归航名单",
            caption = "归航的名单越写越长，有些名字已经不再需要税票。",
            node = { u = 0.74, v = 0.60 },
        },
    },
    camera_rig = {
        radius = 26,
        height = 9,
        center_y = 4,
        drift_deg_per_sec = 3.2,
        fov = 55,
    },
    landmarks = {
        lighthouse = { x = 0, z = -14, height = 16, radius = 1.6, color = { 0.85, 0.62, 0.30 } },
        pier = { x = 10, z = 8, length = 22, width = 3 },
        market_sign = { x = -12, z = 6, size = 5, color = { 0.78, 0.42, 0.25 } },
    },
    skyline = {
        count = 26,
        inner_radius = 34,
        outer_radius = 52,
        min_height = 6,
        max_height = 20,
    },
}
