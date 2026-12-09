const body = document.body;
const pip = document.querySelector('[data-pip]');
const food = document.querySelector('[data-food]');
const alertPage = body.classList.contains('play');

function togglePippo() {
  const cabin = pip.getAttribute('aria-pressed') !== 'true';
  pip.setAttribute('aria-pressed', String(cabin));
  const shortcut = body.classList.contains('p') ? '' : ', клавиша Q';
  pip.setAttribute('aria-label',
    (cabin ? 'Пиппо в салоне, отправить на крышу' : 'Пиппо на крыше, пересадить в салон') + shortcut);
}

function restart(className) {
  body.classList.remove(className);
  void body.offsetWidth;
  body.classList.add(className);
}

pip.addEventListener('click', togglePippo);
document.addEventListener('keydown', (event) => {
  if (event.repeat || event.ctrlKey || event.metaKey || event.altKey) return;
  if (event.code === 'KeyQ') togglePippo();
  if (event.code === 'Space' && alertPage && event.target === body) {
    event.preventDefault();
    restart('play');
  }
  if (event.code === 'KeyR' || event.code === 'KeyJ') {
    body.classList.remove('demo-food', 'demo-cold');
    const cold = event.code === 'KeyJ';
    food.textContent = cold ? 'остыл' : '0:29';
    restart(cold ? 'demo-cold' : 'demo-food');
  }
  if (event.code === 'KeyY') restart('demo-intro');
  if (event.code === 'KeyE') {
    body.classList.remove('play');
    restart('demo-drop');
  }
});

document.querySelectorAll('use').forEach((use) => {
  const fragment = use.getAttribute('href');
  if (!document.getElementById(fragment.slice(1))) {
    use.setAttribute('href', '../../ui_v1/src/icons.svg' + fragment);
  }
});
