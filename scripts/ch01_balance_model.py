import matplotlib.pyplot as plt
import numpy as np
from pathlib import Path

out = Path('/home/ubuntu/遗忘税交付')
out.mkdir(parents=True, exist_ok=True)
plt.rcParams['font.sans-serif'] = ['Noto Sans CJK SC', 'DejaVu Sans']
plt.rcParams['axes.unicode_minus'] = False

segments = ['入口', '镜市探索', '问询', '余述', '编纂', '退潮巷']
# 叙述容量：玩家通过调查与互动获得，编纂与删节消耗
story_gain = np.array([0, 18, 22, 28, 0, 6])
story_cost = np.array([0, 0, 8, 12, 32, 4])
net = np.cumsum(story_gain - story_cost)

# 三类辅助资源：盐晶（分析/试听）、局内信用（购买/贿赂/借潮）、关系资本（非货币）
resource_names = ['盐晶', '局内信用', '关系资本']
start = np.array([18, 12, 0])
income = np.array([16, 9, 6])
spend = np.array([22, 8, 4])
end = start + income - spend

fig, axes = plt.subplots(1, 2, figsize=(14, 5.5), dpi=180)
fig.patch.set_facecolor('#0c1115')
for ax in axes:
    ax.set_facecolor('#111a20')
    for spine in ax.spines.values():
        spine.set_color('#53616b')
    ax.tick_params(colors='#d8d0be')
    ax.xaxis.label.set_color('#d8d0be')
    ax.yaxis.label.set_color('#d8d0be')
    ax.title.set_color('#ead8a7')

ax = axes[0]
x = np.arange(len(segments))
ax.bar(x, story_gain, color='#6d9eaa', label='获得容量')
ax.bar(x, -story_cost, color='#a86462', label='消耗容量')
ax.plot(x, net, color='#e2c77b', marker='o', linewidth=2.4, label='累计净容量')
ax.axhline(0, color='#b7c2c9', linewidth=0.8)
ax.set_xticks(x, segments)
ax.set_ylabel('叙述容量单位')
ax.set_title('第一章叙述容量流动')
ax.legend(facecolor='#111a20', labelcolor='#d8d0be', frameon=False, ncol=3, fontsize=8)
ax.grid(axis='y', color='#34424b', alpha=.45)

ax = axes[1]
x = np.arange(len(resource_names))
w = .24
ax.bar(x-w, start, width=w, color='#8ca6af', label='章节初始')
ax.bar(x, income, width=w, color='#7ca67d', label='章节获得')
ax.bar(x+w, spend, width=w, color='#b77668', label='章节消耗')
for i, val in enumerate(end):
    ax.text(i+w, val+0.6, f'结余 {val:g}', ha='center', color='#e2c77b', fontsize=9)
ax.set_xticks(x, resource_names)
ax.set_ylabel('单位')
ax.set_title('辅助资源收支与结余')
ax.legend(facecolor='#111a20', labelcolor='#d8d0be', frameon=False, fontsize=8)
ax.grid(axis='y', color='#34424b', alpha=.45)

fig.suptitle('《遗忘税》CH01 记忆黑市｜数值平衡原型', color='#f0e6cb', fontsize=14, y=1.02)
fig.tight_layout()
fig.savefig(out / 'ch01_balance_overview.png', bbox_inches='tight', facecolor=fig.get_facecolor())
