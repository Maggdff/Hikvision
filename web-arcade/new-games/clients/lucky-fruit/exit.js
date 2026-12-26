(() => {
  'use strict';
  const trigger = document.getElementById('leave-game');
  const screen = document.getElementById('exit-screen');
  const back = document.getElementById('return-game');
  trigger.addEventListener('click', () => {
    if (screen.open) return;
    screen.showModal();
    window.FruitSound?.setPlayPaused(true);
    back.focus();
  });
  screen.addEventListener('close', () => {
    window.FruitSound?.setPlayPaused(false);
    trigger.focus();
  });
})();
