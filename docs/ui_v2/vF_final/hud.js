const hud = document.body;
const pip = document.querySelector('.pip');
const pause = document.querySelector('.pause');
const isAlert = hud.dataset.scene === 'alert';

function setPippo(cabin) {
  hud.dataset.pip = cabin ? 'cabin' : 'roof';
  pip.setAttribute('aria-pressed', String(cabin));
  pip.setAttribute('aria-label', cabin ? 'Пиппо в салоне. На крышу' : 'Пиппо на крыше. В салон');
}

function replay() {
  setPippo(false);
  hud.classList.remove('play', 'food-live');
  void hud.offsetWidth;
  hud.classList.add(isAlert ? 'play' : 'food-live');
}

function usePippo() {
  if (hud.dataset.scene === 'pickup' || hud.classList.contains('play') &&
      document.querySelector('.edge').getAnimations().some(animation => animation.playState === 'running')) return;
  setPippo(hud.dataset.pip !== 'cabin');
}

pip.addEventListener('click', usePippo);
pause.addEventListener('click', () => {
  const paused = hud.classList.toggle('paused');
  pause.setAttribute('aria-pressed', String(paused));
  pause.setAttribute('aria-label', paused ? 'Продолжить' : 'Пауза');
});

document.querySelector('.leave')?.addEventListener('click', () => {
  location.href = 'drive_L.html';
});

document.addEventListener('keydown', event => {
  if (event.repeat || event.ctrlKey || event.metaKey || event.altKey) return;
  if (event.code === 'KeyQ') usePippo();
  if (event.code === 'Space' && !event.target.closest('button') &&
      (isAlert || hud.dataset.scene === 'hot')) {
    event.preventDefault();
    replay();
  }
  document.querySelector('[data-key="' + event.code + '"]')?.classList.add('held');
});
document.addEventListener('keyup', event => {
  document.querySelector('[data-key="' + event.code + '"]')?.classList.remove('held');
});
window.addEventListener('blur', () => {
  document.querySelectorAll('.held').forEach(button => button.classList.remove('held'));
});
