const state = {
  selectedEvidence: null,
  selectedFrame: '公共共证',
  selectedOmission: null,
  selectedDebt: null,
  comfortMode: false,
  constitution: {},
  stability: 72,
};

const toast = document.querySelector('#toast');
let toastTimer;

function showToast(message) {
  toast.textContent = message;
  toast.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => toast.classList.remove('show'), 3600);
}

function setView(viewName) {
  document.querySelectorAll('.game-screen').forEach((screen) => {
    screen.classList.toggle('active', screen.dataset.view === viewName);
  });
  document.querySelectorAll('.view-tab').forEach((tab) => {
    const active = tab.dataset.viewTarget === viewName;
    tab.classList.toggle('active', active);
    tab.setAttribute('aria-pressed', String(active));
  });
  document.querySelector('#demo-stage').focus({ preventScroll: true });
}

document.querySelectorAll('.view-tab').forEach((tab) => {
  tab.addEventListener('click', () => setView(tab.dataset.viewTarget));
});

document.querySelectorAll('[data-switch-view]').forEach((button) => {
  button.addEventListener('click', () => setView(button.dataset.switchView));
});

document.querySelectorAll('[data-toast]').forEach((button) => {
  button.addEventListener('click', () => showToast(button.dataset.toast));
});

function updateComfortMode() {
  document.body.classList.toggle('comfort-mode', state.comfortMode);
  document.querySelectorAll('[data-comfort-toggle]').forEach((button) => {
    button.textContent = `◌　舒适模式：${state.comfortMode ? '开' : '关'}`;
  });
  showToast(state.comfortMode
    ? '舒适模式已开启：雨幕、波形与环境错位已降低，事实摘要保持完整。'
    : '舒适模式已关闭：恢复默认感知呈现。');
}

document.querySelectorAll('[data-comfort-toggle]').forEach((button) => {
  button.addEventListener('click', () => {
    state.comfortMode = !state.comfortMode;
    updateComfortMode();
  });
});

const evidenceTitle = document.querySelector('#evidence-title');
const evidenceSource = document.querySelector('#evidence-source');
const evidenceMeaning = document.querySelector('#evidence-meaning');
const conflictButton = document.querySelector('#conflict-button');

document.querySelectorAll('.evidence-card').forEach((card) => {
  card.addEventListener('click', () => {
    document.querySelectorAll('.evidence-card').forEach((entry) => entry.classList.remove('focus'));
    card.classList.add('focus');
    state.selectedEvidence = card;
    evidenceTitle.textContent = card.dataset.evidence;
    evidenceSource.textContent = `来源：${card.dataset.source}`;
    evidenceMeaning.textContent = card.dataset.meaning;
    conflictButton.disabled = false;
    conflictButton.textContent = `⚖　标记「${card.dataset.evidence}」的矛盾`;
  });
});

conflictButton.addEventListener('click', () => {
  if (!state.selectedEvidence) return;
  state.selectedEvidence.classList.toggle('contradiction');
  const isMarked = state.selectedEvidence.classList.contains('contradiction');
  showToast(isMarked
    ? `已记录：${state.selectedEvidence.dataset.evidence} 与其他陈述存在冲突。系统不判定哪一方正确。`
    : `已移除：${state.selectedEvidence.dataset.evidence} 的玩家标记。`);
});

const stabilityValue = document.querySelector('#stability-value');
const stabilityFill = document.querySelector('#stability-fill');
const clueNote = document.querySelector('#clue-note');
const viewpointOwner = document.querySelector('#viewpoint-owner');
const viewpointLine = document.querySelector('#viewpoint-line');

document.querySelectorAll('.viewpoint').forEach((button) => {
  button.addEventListener('click', () => {
    document.querySelectorAll('.viewpoint').forEach((entry) => entry.classList.remove('active'));
    button.classList.add('active');
    viewpointOwner.textContent = button.dataset.owner;
    viewpointLine.textContent = button.dataset.line;
    clueNote.innerHTML = `<strong>${button.dataset.viewpoint}</strong>：${button.dataset.line}<br />这是一种观看位置，不是一份标准答案。`;
    showToast(`已切换至 ${button.dataset.viewpoint}。感知来源已在左下声纹卡中更新。`);
  });
});

document.querySelector('#scan-trace').addEventListener('click', () => {
  state.stability = Math.max(18, state.stability - 12);
  stabilityValue.textContent = `${state.stability}%`;
  stabilityFill.style.width = `${state.stability}%`;
  if (state.stability <= 35) {
    clueNote.innerHTML = '稳定度较低：视觉错位将出现。<br /><strong>事实替代：</strong>火势之前，楼道里有人听见了铃声。';
    showToast('余述开始错位。舒适模式中会降低表现强度，但不会隐藏这条事实。');
  } else {
    showToast('扫描完成：你听见了被雨声压住的铜铃。稳定度已下降，但余述仍可继续探索。');
  }
});

const chosenFrame = document.querySelector('#chosen-frame');
const chosenOmission = document.querySelector('#chosen-omission');
const chosenDebt = document.querySelector('#chosen-debt');
const reviewCompilation = document.querySelector('#review-compilation');
const confirmDialog = document.querySelector('#confirm-dialog');
const dialogFrame = document.querySelector('#dialog-frame');
const dialogOmission = document.querySelector('#dialog-omission');
const dialogDebt = document.querySelector('#dialog-debt');

document.querySelectorAll('.frame-card').forEach((card) => {
  card.addEventListener('click', () => {
    document.querySelectorAll('.frame-card').forEach((entry) => {
      const selected = entry === card;
      entry.classList.toggle('selected', selected);
      entry.setAttribute('aria-checked', String(selected));
    });
    state.selectedFrame = card.dataset.frame;
    chosenFrame.textContent = state.selectedFrame;
    showToast(`已草拟「${state.selectedFrame}」。在明确确认前，你仍可返回重选。`);
  });
});

document.querySelectorAll('[data-omission]').forEach((button) => {
  button.addEventListener('click', () => {
    document.querySelectorAll('[data-omission]').forEach((entry) => {
      const selected = entry === button;
      entry.classList.toggle('selected', selected);
      entry.setAttribute('aria-checked', String(selected));
    });
    state.selectedOmission = button.dataset.omission;
    state.selectedDebt = button.dataset.debt;
    chosenOmission.textContent = state.selectedOmission;
    chosenDebt.textContent = state.selectedDebt;
    reviewCompilation.disabled = false;
    showToast(`已选择删节「${state.selectedOmission}」。请阅读它将留下的表现代价。`);
  });
});

reviewCompilation.addEventListener('click', () => {
  dialogFrame.textContent = state.selectedFrame;
  dialogOmission.textContent = state.selectedOmission;
  dialogDebt.textContent = state.selectedDebt;
  confirmDialog.showModal();
});

document.querySelector('#dialog-back').addEventListener('click', () => confirmDialog.close());

const confirmButton = document.querySelector('#dialog-confirm');
let holdTimer;
let holdStart;

function beginHold(event) {
  event.preventDefault();
  holdStart = performance.now();
  confirmButton.classList.add('holding');
  confirmButton.textContent = '继续按住以写入记录…';
  holdTimer = window.setTimeout(() => {
    holdTimer = undefined;
    confirmButton.textContent = '已写入章节记录';
    confirmDialog.close();
    showToast(`已确认：${state.selectedFrame}；已删去：${state.selectedOmission}。稳定事件、检查点与债务表现应由引擎事务同时写入。`);
    document.querySelector('#saved-count').textContent = '4 / 5';
    confirmButton.classList.remove('holding');
    confirmButton.textContent = '按住以确认';
  }, 1200);
}

function cancelHold() {
  if (!holdTimer) return;
  clearTimeout(holdTimer);
  holdTimer = undefined;
  confirmButton.classList.remove('holding');
  confirmButton.textContent = '按住以确认';
  if (performance.now() - holdStart < 1200) showToast('确认已取消。记录尚未写入，你可以返回重看后果。');
}

['pointerdown', 'keydown'].forEach((eventName) => {
  confirmButton.addEventListener(eventName, (event) => {
    if (eventName === 'keydown' && ![' ', 'Enter'].includes(event.key)) return;
    beginHold(event);
  });
});
['pointerup', 'pointerleave', 'pointercancel', 'keyup'].forEach((eventName) => {
  confirmButton.addEventListener(eventName, cancelHold);
});

const axisCount = document.querySelector('#axis-count');
const constitutionNote = document.querySelector('#constitution-note');
const submitConstitution = document.querySelector('#submit-constitution');
const constitutionDialog = document.querySelector('#constitution-dialog');
const constitutionSummary = document.querySelector('#constitution-summary');

function updateConstitutionState() {
  const count = Object.keys(state.constitution).length;
  axisCount.textContent = `${count} / 9`;
  submitConstitution.disabled = count !== 9;
  constitutionNote.textContent = count === 9
    ? '九条规则均已单独选择。请先阅读完整摘要，再签认宪章。'
    : `还有 ${9 - count} 条规则尚未签认。论据可以参考，但不会替你选择。`;
}

document.querySelectorAll('.axis-card').forEach((card) => {
  card.querySelectorAll('button').forEach((button) => {
    button.addEventListener('click', () => {
      card.querySelectorAll('button').forEach((entry) => entry.classList.toggle('selected', entry === button));
      card.classList.add('confirmed');
      state.constitution[card.dataset.axis] = button.dataset.choice;
      updateConstitutionState();
      showToast(`已草拟条款：${button.dataset.choice}。这不是自动推荐；最终提交前仍可逐条修改。`);
    });
  });
});

submitConstitution.addEventListener('click', () => {
  constitutionSummary.innerHTML = '';
  document.querySelectorAll('.axis-card').forEach((card) => {
    const item = document.createElement('li');
    const title = card.querySelector('p').textContent.replace(/^\d+　/, '');
    item.textContent = `${title}：${state.constitution[card.dataset.axis]}`;
    constitutionSummary.appendChild(item);
  });
  constitutionDialog.showModal();
});

document.querySelector('#constitution-back').addEventListener('click', () => constitutionDialog.close());
document.querySelector('#constitution-confirm').addEventListener('click', () => {
  constitutionDialog.close();
  showToast('宪章已签认。正式实现中应写入九条独立确认事件，并在完整校验后生成 constitution.axes。');
});

updateConstitutionState();
