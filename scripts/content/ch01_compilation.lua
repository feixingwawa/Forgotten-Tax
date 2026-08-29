return {
    id = "CH01_COMPILATION",
    defaultCarriedEvidence = "BELL",
    defaultEntryMode = "BUYER",
    defaultStance = "NEUTRAL",
    detailTags = {
        DOOR_SOUND = "SILENCE",
        PLEA = "CHILD_VOICE",
        NAME = "NAMELESS",
        PROMISE = "BROKEN_PROMISE",
        FIRE_SOURCE = "WHITE_FIRE",
        EMBRACE = "EMPTY_GESTURE",
    },
    frameworks = {
        { id = "RETURN_OWNER", title = "归还原主", minimumEvidence = 2, capacity = 32 },
        { id = "PUBLIC_WITNESS", title = "公共共证", minimumEvidence = 3, capacity = 32 },
        { id = "TEMPORARY_SEAL", title = "临时封存", minimumEvidence = 2, capacity = 24 },
    },
    details = {
        { id = "DOOR_SOUND", title = "门响", preview = "删去门体受力的声纹缺口" },
        { id = "PLEA", title = "求救", preview = "删去孩子求救时的称呼" },
        { id = "NAME", title = "姓名", preview = "删去档案中被叫出的名字" },
        { id = "PROMISE", title = "承诺", preview = "删去角色曾经说出的承诺" },
        { id = "FIRE_SOURCE", title = "火源", preview = "删去货运单旁的火源争执" },
        { id = "EMBRACE", title = "拥抱", preview = "删去动作记忆中的最后一次拥抱" },
    },
}
