const body = document.body;
const pip = document.querySelector('.pip');
const alertPage = body.dataset.scene === 'alert';

function togglePippo() {
  const cabin = pip.getAttribute('aria-pressed') !== 'true';
  pip.setAttribute('aria-pressed', String(cabin));
  pip.setAttribute('aria-label', cabin ? 'Пиппо в салоне. Пересадить на крышу' :
    'Пиппо на крыше. Пересадить в салон');
}

function preview(className) {
  body.classList.remove('play', 'demo-drop', 'demo-food', 'demo-intro', 'demo-route');
  void body.offsetWidth;
  body.classList.add(className);
}

pip.addEventListener('click', togglePippo);
document.addEventListener('keydown', (event) => {
  if (event.repeat || event.ctrlKey || event.metaKey || event.altKey) return;
  if (event.code === 'KeyQ') togglePippo();
  if (event.code === 'Space' && alertPage && !event.target.closest('button')) {
    event.preventDefault();
    preview('play');
  }
  if (event.code === 'Digit1' || event.code === 'Digit2') {
    document.querySelector('.food span').textContent =
      event.code === 'Digit1' ? 'Хачапури · 0:29' : 'Хачапури остыл';
    preview('demo-food');
  }
  if (event.code === 'Digit3') preview('demo-drop');
  if (event.code === 'Digit4') preview('demo-intro');
  if (event.code === 'Digit5') preview('demo-route');
});
