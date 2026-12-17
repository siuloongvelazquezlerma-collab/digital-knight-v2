/*
  EFECTO DE NIEVE SEPARADO
  ------------------------
  No modifica script.js ni main-optimizado.js.
  Se carga solo en index.html y main.html.
*/
(function initChristmasSnow() {
  const canvas = document.getElementById('christmas-snow')
    || document.getElementById('snow');

  if (!canvas) return;
  if (canvas.dataset.christmasReady === 'true') return;
  canvas.dataset.christmasReady = 'true';

  const ctx = canvas.getContext('2d');
  if (!ctx) return;

  const isDoomsdayOpening = canvas.id === 'snow'
    && document.getElementById('opening')?.classList.contains('doomsday-theme');
  const snowStartedAt = performance.now();
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  let width = 0;
  let height = 0;
  let flakes = [];
  let animationFrame = 0;

  function createFlake(fromAnywhere) {
    const radius = 1.2 + Math.random() * 3.4;
    return {
      x: Math.random() * width,
      y: fromAnywhere ? Math.random() * height : -12 - Math.random() * 180,
      radius,
      speed: 0.45 + Math.random() * 1.35,
      drift: -0.32 + Math.random() * 0.64,
      opacity: 0.42 + Math.random() * 0.58
    };
  }

  function resize() {
    const scale = Math.min(window.devicePixelRatio || 1, 2);
    width = window.innerWidth;
    height = window.innerHeight;

    canvas.width = Math.round(width * scale);
    canvas.height = Math.round(height * scale);
    canvas.style.width = width + 'px';
    canvas.style.height = height + 'px';
    ctx.setTransform(scale, 0, 0, scale, 0, 0);

    const count = Math.min(150, Math.max(45, Math.round((width * height) / 9000)));
    flakes = Array.from({ length: count }, () => createFlake(true));
  }

  function draw() {
    ctx.clearRect(0, 0, width, height);

    const colorProgress = isDoomsdayOpening
      ? (reducedMotion ? 1 : Math.min((performance.now() - snowStartedAt) / 18000, 1))
      : 0;
    const red = Math.round(255 + (28 - 255) * colorProgress);
    const green = Math.round(255 + (166 - 255) * colorProgress);
    const blue = Math.round(255 + (106 - 255) * colorProgress);

    flakes.forEach((flake, index) => {
      flake.y += flake.speed;
      flake.x += flake.drift + Math.sin(flake.y * 0.012) * 0.15;

      if (flake.y > height + 12 || flake.x < -20 || flake.x > width + 20) {
        flakes[index] = createFlake(false);
      }

      ctx.beginPath();
      ctx.arc(flake.x, flake.y, flake.radius, 0, Math.PI * 2);
      ctx.fillStyle = `rgba(${red},${green},${blue},${flake.opacity})`;
      ctx.fill();
    });

    if (!window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      animationFrame = requestAnimationFrame(draw);
    }
  }

  window.addEventListener('resize', resize, { passive: true });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) {
      cancelAnimationFrame(animationFrame);
    } else if (!window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      draw();
    }
  });

  if (canvas && canvas.id === 'christmas-snow' && document.body) {
    document.body.classList.remove('christmas-page-enter');
  }

  resize();
  draw();
})();
