
const MAX = 400;
const EJES = ['roll', 'pitch', 'yaw'];

const unir = (a, v) =>
  a.length
    ? v + 360 * Math.round((a[a.length - 1] - v) / 360)
    : v;

// Gráfico de orientación: DMP vs Software.
export function crearGraficos(canvas) {
  Chart.defaults.color = '#8fb0c9';
  Chart.defaults.borderColor = '#17395a';

  const H = {
    t: [],
    dmp: {},
    sw: {},
  };

  EJES.forEach(e => {
    H.dmp[e] = [];
    H.sw[e] = [];
  });

  let eje = 'roll';
  let pausa = false;

  const A = new Chart(canvas, {
    type: 'line',

    data: {
      labels: H.t,
      datasets: [
        {
          label: 'DMP',
          borderColor: '#19d3c5',
          backgroundColor: '#19d3c5',
          data: H.dmp[eje],
          tension: .15,
          pointRadius: 0,
          borderWidth: 1.8,
        },
        {
          label: 'Software',
          borderColor: '#ff4f9a',
          backgroundColor: '#ff4f9a',
          data: H.sw[eje],
          tension: .15,
          pointRadius: 0,
          borderWidth: 1.8,
        },
      ],
    },

    options: {
      animation: false,
      responsive: true,
      maintainAspectRatio: false,

      interaction: {
        mode: 'nearest',
        intersect: false,
      },

      scales: {
        x: {
          ticks: {
            maxTicksLimit: 6,
            callback: (_, i) => (+H.t[i]).toFixed(0) + ' s',
          },
        },
        y: {
          title: {
            display: true,
            text: 'Grados (°)',
          },
        },
      },

      plugins: {
        legend: {
          labels: {
            boxWidth: 12,
          },
        },
      },
    },
  });

  return {
    push(t, e1, e2) {
      EJES.forEach(e => {
        H.dmp[e].push(unir(H.dmp[e], e1[e]));
        H.sw[e].push(unir(H.sw[e], e2[e]));
      });

      H.t.push(t);

      if (H.t.length > MAX) {
        H.t.shift();

        EJES.forEach(e => {
          H.dmp[e].shift();
          H.sw[e].shift();
        });
      }
    },

    dibujar() {
      if (!pausa) A.update('none');
    },

    setEje(e) {
      if (!EJES.includes(e)) return;

      eje = e;
      A.data.datasets[0].data = H.dmp[e];
      A.data.datasets[1].data = H.sw[e];
      A.update('none');
    },

    limpiar() {
      H.t.length = 0;

      EJES.forEach(e => {
        H.dmp[e].length = 0;
        H.sw[e].length = 0;
      });

      A.update('none');
    },

    pausar(v) {
      pausa = v;
    },
  };
}
