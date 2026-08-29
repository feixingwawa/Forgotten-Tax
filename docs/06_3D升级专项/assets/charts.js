/* ============================================================
 * 《遗忘税》平台内 3D 升级 PRD V2.0 · 图表与原型控制器
 * 依赖：./_shared/js/echarts.min.js
 * 职责：
 *   1. 图 1 —— 各阶段工期估算区间（人·周）横向分组条形图（T1–T4）
 *   2. initDemo() —— FR-11 ~ FR-19 八个交互原型的统一入口
 * ============================================================ */
(function () {
  'use strict';

  /* ---------- 公共：从 CSS 变量取色 ---------- */
  var cs = getComputedStyle(document.documentElement);
  function v(name, fallback) {
    var val = cs.getPropertyValue(name);
    val = val && val.trim();
    return val || fallback;
  }
  var C_ACCENT  = v('--accent', '#14406b');
  var C_ACCENT2 = v('--accent2', '#0f766e');
  var C_INK     = v('--ink', '#141d29');
  var C_MUTED   = v('--muted', '#55677a');
  var C_RULE    = v('--rule', '#d5dfe9');
  var C_WARN    = v('--warn', '#8a4b12');

  /* ============================================================
   * 1. 图 1 · 各阶段工期估算区间（人·周，内部估算）
   *    数据与 PRD §06 正文一致：
   *    T1 视差与转场        乐观 3 / 保守 6
   *    T2 角色移动与章节枢纽 乐观 5 / 保守 10（新范式攻坚，风险前置）
   *    T3 余述与运镜        乐观 4 / 保守 7
   *    T4 补夜号与定版      乐观 7 / 保守 14（S3 标杆 + Go/No-Go）
   * ============================================================ */
  function renderChartBar() {
    var el = document.getElementById('chart-bar');
    if (!el || typeof echarts === 'undefined') return;

    var chart = echarts.init(el, null, { renderer: 'svg' });
    chart.setOption({
      animation: false,
      grid: {
        left: 150,
        right: 56,
        top: 44,
        bottom: 40,
        containLabel: false
      },
      legend: {
        top: 4,
        right: 8,
        itemWidth: 14,
        itemHeight: 10,
        itemGap: 18,
        textStyle: { color: C_MUTED, fontSize: 13 }
      },
      tooltip: {
        trigger: 'axis',
        axisPointer: { type: 'shadow' },
        appendToBody: true,
        backgroundColor: '#ffffff',
        borderColor: C_RULE,
        textStyle: { color: C_INK, fontSize: 13 },
        formatter: function (params) {
          var lines = [params[0].name];
          params.forEach(function (p) {
            lines.push(p.marker + p.seriesName + '：' + p.value + ' 人·周');
          });
          return lines.join('<br/>');
        }
      },
      xAxis: {
        type: 'value',
        name: '人·周',
        nameTextStyle: { color: C_MUTED, fontSize: 12 },
        minInterval: 1,
        splitLine: { lineStyle: { color: C_RULE } },
        axisLabel: { color: C_MUTED, fontSize: 12 }
      },
      yAxis: {
        type: 'category',
        data: ['T1 视差与转场', 'T2 角色移动与章节枢纽', 'T3 余述与运镜', 'T4 补夜号与定版'],
        axisTick: { show: false },
        axisLine: { lineStyle: { color: C_RULE } },
        axisLabel: { color: C_INK, fontSize: 13 }
      },
      series: [
        {
          name: '乐观估计',
          type: 'bar',
          barWidth: 16,
          data: [3, 5, 4, 7],
          itemStyle: { color: C_ACCENT, borderRadius: [0, 3, 3, 0] },
          label: {
            show: true,
            position: 'right',
            color: C_ACCENT,
            fontSize: 12,
            formatter: '{c}'
          }
        },
        {
          name: '保守估计',
          type: 'bar',
          barWidth: 16,
          data: [6, 10, 7, 14],
          itemStyle: { color: C_ACCENT2, borderRadius: [0, 3, 3, 0] },
          label: {
            show: true,
            position: 'right',
            color: C_ACCENT2,
            fontSize: 12,
            formatter: '{c}'
          }
        }
      ]
    });

    window.addEventListener('resize', function () { chart.resize(); });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', renderChartBar);
  } else {
    renderChartBar();
  }

  /* ============================================================
   * 2. initDemo(type, value, el) —— 原型交互统一入口
   *
   *    quality : high / mid / off      → #q-title #q-text #q-warn
   *    city    : ch01 / ch02 / ch03    → #city-cap
   *    recol   : P1 / P2 / P3          → #recol-tag
   *    stab    : 0–100                 → #recol-stab #recol-val #recol-note
   *    cine    : seg1 / seg2 / skip    → #cine-chip
   *    explore : walk / npc / task     → #bn-player #bn-chip #bn-hint（SVG 环路行走）
   *    move    : idle / walk / block   → #mv-chip #mv-pc #mv-joy #mv-hint
   *    npc     : far / near / talk     → #npc-chip #npc-ring #npc-pc #npc-name #npc-btn #npc-hint
   *    task    : todo / doing / done   → #task-marker #task-btn #task-chip #task-note
   * ============================================================ */

  function activate(el) {
    // 同一工具栏内互斥高亮：清除兄弟节点的 active，再点亮当前项。
    if (!el) return;
    var group = el.parentElement;
    if (!group) return;
    Array.prototype.forEach.call(group.children, function (btn) {
      btn.classList.remove('active');
    });
    el.classList.add('active');
  }

  /* ---------- explore：FR-16 环形通路行走动画 ----------
   * SVG viewBox 400×240，环路椭圆：圆心 (200,124)，rx 132，ry 70。
   * 玩家初始角 θ0=2.0 rad；NPC 最近环点 θ≈-0.95 rad；
   * 录音台任务点最近环点 θ≈3.93 rad。 */
  var EXPLORE_RING = { cx: 200, cy: 124, rx: 132, ry: 70 };
  var EXPLORE_TH0 = 2.0;
  var EXPLORE_TARGETS = { npc: -0.95, task: 3.93 };
  var exploreRaf = null;

  function explorePoint(theta) {
    return {
      x: EXPLORE_RING.cx + EXPLORE_RING.rx * Math.cos(theta),
      y: EXPLORE_RING.cy + EXPLORE_RING.ry * Math.sin(theta)
    };
  }

  function easeInOut(t) {
    return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
  }

  function exploreWalkTo(targetTheta, onArrive) {
    var player = document.getElementById('bn-player');
    if (!player) return;
    if (exploreRaf) window.cancelAnimationFrame(exploreRaf);

    var from = { x: parseFloat(player.getAttribute('cx')) || 158, y: parseFloat(player.getAttribute('cy')) || 172 };
    // 从当前实际位置反推起始角，保证连续点击时动画自然衔接
    var dx = (from.x - EXPLORE_RING.cx) / EXPLORE_RING.rx;
    var dy = (from.y - EXPLORE_RING.cy) / EXPLORE_RING.ry;
    var th0 = Math.atan2(dy, dx);
    if (th0 < 0) th0 += Math.PI * 2;
    var th1 = targetTheta < 0 ? targetTheta + Math.PI * 2 : targetTheta;
    // 取较短弧方向
    if (th1 - th0 > Math.PI) th1 -= Math.PI * 2;
    if (th0 - th1 > Math.PI) th1 += Math.PI * 2;

    var dur = Math.min(1600, 420 + Math.abs(th1 - th0) * 260);
    var start = null;
    function step(ts) {
      if (start === null) start = ts;
      var k = Math.min(1, (ts - start) / dur);
      var th = th0 + (th1 - th0) * easeInOut(k);
      var p = explorePoint(th);
      player.setAttribute('cx', p.x.toFixed(1));
      player.setAttribute('cy', p.y.toFixed(1));
      if (k < 1) {
        exploreRaf = window.requestAnimationFrame(step);
      } else if (onArrive) {
        exploreRaf = null;
        onArrive();
      }
    }
    exploreRaf = window.requestAnimationFrame(step);
  }

  /* ---------- QUALITY / CITY / RECOL / STAB 文案（FR-11～14，保持不变） ---------- */
  var QUALITY = {
    high: {
      title: '精致档 · 全部 S1–S3 能力开启',
      text: '三层视差、S2 固定机位 3D、补夜号 S3 可控探索全部按上限规格渲染：雨幕粒子、单动态光源、完整雾效均启用。适用于近期旗舰设备。',
      warn: ''
    },
    mid: {
      title: '流畅档 · 默认推荐',
      text: '保留全部 3D 场景与机位结构，关闭雨幕粒子与动态光源，S3 自动回落为 S2 行为。画面骨架不变，帧率优先。',
      warn: '默认档位。实机检测持续低于 25 FPS 达 10 秒时会弹一次性提示，建议切至本档。'
    },
    off: {
      title: '关闭 3D · 全量回落 S0 等价物',
      text: '余述重建回到现有 2D 插画版，城市过场回到静态图版，运镜时刻回到文本交代版；探索场景退回菜单列表版枢纽。玩法信息量与线索可读性与 3D 版完全一致。',
      warn: '「关闭 3D 必须可通关」是硬性验收门：任何新增 3D 页面未在回落映射表中登记等价物前，不允许合入。'
    }
  };

  var CITY = {
    ch01: '记忆黑市：白天在这里典当的记忆，夜里会被潮水原样退还——利息是遗忘本身。',
    ch02: '补夜号：灯船每晚出海补足城市欠下的黑暗，船员名册却从未在任何港口登记过。',
    ch03: '归航名单：潮水退去后留在滩涂上的名字，据说念出一个，就有一个债主上岸。'
  };

  var RECOL_TAG = {
    P1: '观看位置 · P1 厨房',
    P2: '观看位置 · P2 楼道',
    P3: '观看位置 · P3 储物间'
  };

  function stabNote(val) {
    if (val >= 75) {
      return '清晰静止：画面稳定，声源归位，字幕无水痕——该位置的证言以最完整的形态呈现。';
    }
    if (val >= 40) {
      return '轻微错位：雨幕渐密，声源开始错位，字幕边缘出现水痕。';
    }
    if (val > 0) {
      return '严重错位：浓密雨幕遮蔽场景，镜头漂移加剧，字幕水痕明显，但线索说明列表始终完整可读。';
    }
    return '几乎无法观察：稳定度归零不判失败，仅表现为该位置无法观察——切换其他位置即可互补。';
  }

  /* ---------- move：FR-17 摇杆移动三态 ---------- */
  var MOVE = {
    idle: {
      chip: '待命',
      pc: { left: '50%', top: '56%' },
      nub: 'translate(-50%, -50%)',
      hint: '① 左下虚拟摇杆 · ② 角色剪影 · ③ 镜头始终以固定俯角跟随'
    },
    walk: {
      chip: '移动中 · 镜头滞后跟随',
      pc: { left: '64%', top: '42%' },
      nub: 'translate(calc(-50% + 15px), calc(-50% + 15px))',
      hint: '推杆即沿对应方向匀速行走，回中即停——无加速度调校、无跳跃奔跑区分'
    },
    block: {
      chip: '边界拦截 · 贴边滑动',
      pc: { left: '80%', top: '30%' },
      nub: 'translate(calc(-50% + 22px), calc(-50% - 8px))',
      hint: '到达导航网格边缘不越界，改为贴边滑动——可达性全部由内容层显式声明（NFR-13）'
    }
  };

  /* ---------- npc：FR-18 对话圈三态 ---------- */
  var NPC = {
    far: {
      chip: '未在对话圈内',
      pc: { left: '26%', top: '62%' },
      ringOn: false, nameLit: false, btnShow: false,
      hint: '① 名牌常驻 · ② 虚线圈即触发判定 · ③ 入圈浮现按钮'
    },
    near: {
      chip: '已入圈 · 交互按钮浮现',
      pc: { left: '55%', top: '49%' },
      ringOn: true, nameLit: true, btnShow: true,
      hint: '名牌点亮，「对话」按钮浮现在最近的 NPC 身上——点击确认才开聊，不做碰上强制触发'
    },
    talk: {
      chip: '对话中 · 移动输入锁定',
      pc: { left: '58%', top: '51%' },
      ringOn: true, nameLit: true, btnShow: true,
      hint: '摇杆与按钮隐藏，由 P2 已验收的对话运行器播放既有对话图；结束后回探索态并解锁输入'
    }
  };

  /* ---------- task：FR-19 任务点三态 ---------- */
  var TASK = {
    todo: {
      cls: '',
      chip: '可接取',
      btn: '接取',
      note: '菱形空心＝可接取；实心闪烁＝进行中；金色＝可提交（① 三态）'
    },
    doing: {
      cls: 'doing',
      chip: '进行中 · 录音取证',
      btn: '查看',
      note: '进行中：实心菱形静默；「查看」打开既有任务详情面板（S0 页面复用）'
    },
    done: {
      cls: 'done',
      chip: '可提交',
      btn: '提交',
      note: '「提交」把完成意图交给结果提交器原子写状态——表现层自始至终无写入资格'
    }
  };

  window.initDemo = function (type, value, el) {
    switch (type) {

      case 'quality': {
        activate(el);
        var q = QUALITY[value] || QUALITY.mid;
        var t = document.getElementById('q-title');
        var x = document.getElementById('q-text');
        var w = document.getElementById('q-warn');
        if (t) t.textContent = q.title;
        if (x) x.textContent = q.text;
        if (w) w.textContent = q.warn;
        break;
      }

      case 'city': {
        activate(el);
        var cap = document.getElementById('city-cap');
        if (cap) cap.textContent = CITY[value] || '';
        break;
      }

      case 'recol': {
        activate(el);
        var tag = document.getElementById('recol-tag');
        if (tag) tag.textContent = RECOL_TAG[value] || '';
        break;
      }

      case 'stab': {
        var n = Math.max(0, Math.min(100, parseInt(value, 10) || 0));
        var bar = document.getElementById('recol-stab');
        var num = document.getElementById('recol-val');
        var note = document.getElementById('recol-note');
        if (bar) {
          bar.style.width = n + '%';
          bar.style.background = n >= 75 ? C_ACCENT2 : (n >= 40 ? C_ACCENT : C_WARN);
        }
        if (num) num.textContent = n + '%';
        if (note) note.textContent = stabNote(n);
        break;
      }

      case 'cine': {
        activate(el);
        var chip = document.getElementById('cine-chip');
        if (chip) {
          if (value === 'seg1') chip.textContent = '▶ 运镜 · 第 1/3 段';
          else if (value === 'seg2') chip.textContent = '▶ 运镜 · 第 2/3 段';
          else chip.textContent = '已跳过 · 无状态差异';
        }
        break;
      }

      case 'explore': {
        activate(el);
        var bnChip = document.getElementById('bn-chip');
        var bnHint = document.getElementById('bn-hint');
        if (value === 'walk') {
          if (bnChip) bnChip.textContent = 'B1 拍卖前厅 · 探索中';
          if (bnHint) bnHint.textContent = '沿环形主通路移动中……接近目标后交互按钮才会浮现';
          exploreWalkTo(EXPLORE_TARGETS.npc - 0.35, null);
        } else if (value === 'npc') {
          if (bnChip) bnChip.textContent = 'B1 拍卖前厅 · 对话圈已入';
          if (bnHint) bnHint.textContent = '名牌点亮 · 「对话」按钮浮现 · 点击载入该 NPC 的既有对话图';
          exploreWalkTo(EXPLORE_TARGETS.npc, null);
        } else if (value === 'task') {
          if (bnChip) bnChip.textContent = 'B1 拍卖前厅 · 任务点入圈';
          if (bnHint) bnHint.textContent = '「查看 / 提交」按钮浮现 · 完成意图提交给既有任务系统（FR-19）';
          exploreWalkTo(EXPLORE_TARGETS.task, null);
        }
        break;
      }

      case 'move': {
        activate(el);
        var m = MOVE[value] || MOVE.idle;
        var mvChip = document.getElementById('mv-chip');
        var mvPc = document.getElementById('mv-pc');
        var mvJoyNub = document.querySelector('#mv-joy i');
        var mvHint = document.getElementById('mv-hint');
        if (mvChip) mvChip.textContent = m.chip;
        if (mvPc) {
          mvPc.style.left = m.pc.left;
          mvPc.style.top = m.pc.top;
        }
        if (mvJoyNub) mvJoyNub.style.transform = m.nub;
        if (mvHint) mvHint.textContent = m.hint;
        break;
      }

      case 'npc': {
        activate(el);
        var s = NPC[value] || NPC.far;
        var npcChip = document.getElementById('npc-chip');
        var npcRing = document.getElementById('npc-ring');
        var npcPc = document.getElementById('npc-pc');
        var npcName = document.getElementById('npc-name');
        var npcBtn = document.getElementById('npc-btn');
        var npcHint = document.getElementById('npc-hint');
        if (npcChip) npcChip.textContent = s.chip;
        if (npcRing) npcRing.classList.toggle('on', s.ringOn);
        if (npcPc) {
          npcPc.style.left = s.pc.left;
          npcPc.style.top = s.pc.top;
        }
        if (npcName) npcName.classList.toggle('lit', s.nameLit);
        if (npcBtn) npcBtn.hidden = !s.btnShow;
        if (npcHint) npcHint.textContent = s.hint;
        break;
      }

      case 'task': {
        activate(el);
        var st = TASK[value] || TASK.todo;
        var marker = document.getElementById('task-marker');
        var taskBtn = document.getElementById('task-btn');
        var taskChip = document.getElementById('task-chip');
        var taskNote = document.getElementById('task-note');
        if (marker) {
          marker.classList.remove('doing', 'done');
          if (st.cls) marker.classList.add(st.cls);
        }
        if (taskBtn) taskBtn.textContent = st.btn;
        if (taskChip) taskChip.textContent = st.chip;
        if (taskNote) taskNote.textContent = st.note;
        break;
      }
    }
  };
})();
