const MAX = 400;
const EJES = ['roll', 'pitch', 'yaw'];

  // canvases = { roll, pitch, yaw }
  export function crearGraficos(canvases) {
    Chart.defaults.color = '#8fb0c9';
    Chart.defaults.borderColor = '#17395a';

    const H = { t: [], dmp: {}, sw: {} };
    EJES.forEach(e => { H.dmp[e] = []; H.sw[e] = []; });
    let pausa = false;

    const serie = (label, color, data) => ({
    label, data, borderColor: color, backgroundColor: color,
    tension: 0, pointRadius: 0, borderWidth: 1.8,
    segment: {
      borderColor: ctx =>
        Math.abs(ctx.p1.parsed.y - ctx.p0.parsed.y) > 180 ? 'transparent' : undefined,
    },
  });

  const charts = EJES.map(e => new Chart(canvases[e], {
    type: 'line',
    data: {
      labels: H.t,
      datasets: [serie('DMP', '#19d3c5', H.dmp[e]), serie('Software', '#ff4f9a', H.sw[e])],
    },
    options: {
      animation: false,
      responsive: true,
      maintainAspectRatio: false,
      interaction: { mode: 'nearest', intersect: false },
      scales: {
        x: {
          ticks: {
            maxTicksLimit: 6,
            callback(v) { return (+this.getLabelForValue(v)).toFixed(0) + ' s'; },
          },
        },
        y: {
          min: -180,
          max: 180,
          ticks: { stepSize: 90 },
          title: { display: true, text: 'Grados (°)' },
        },
      },
      plugins: {
        title: { display: true, text: e[0].toUpperCase() + e.slice(1) },
        legend: { labels: { boxWidth: 12 } },
      },
    },
  }));

  return {
    push(t, e1, e2) {
      EJES.forEach(e => {
        H.dmp[e].push(e1[e]);
        H.sw[e].push(e2[e]);
      });
      H.t.push(t);
      if (H.t.length > MAX) {
        H.t.shift();
        EJES.forEach(e => { H.dmp[e].shift(); H.sw[e].shift(); });
      }
    },
    dibujar() { if (!pausa) charts.forEach(c => c.update('none')); },
    limpiar() {
      H.t.length = 0;
      EJES.forEach(e => { H.dmp[e].length = 0; H.sw[e].length = 0; });
      charts.forEach(c => c.update('none'));
    },
    pausar(v) { pausa = v; },
  };
}