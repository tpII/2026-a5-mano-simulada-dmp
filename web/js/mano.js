import * as THREE from 'three';

// Material degradé + grilla de malla, inspirado en la mano de referencia.
const VS = `varying vec3 vN; varying vec3 vNv; varying vec2 vUv;
void main(){ vUv = uv; vN = normalize(mat3(modelMatrix) * normal); vNv = normalize(normalMatrix * normal);
gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }`;
const FS = `uniform vec3 c1; uniform vec3 c2; uniform vec3 c3; uniform vec2 grid;
varying vec3 vN; varying vec3 vNv; varying vec2 vUv;
void main(){
  float a = vN.y * .5 + .5, b = vN.x * .5 + .5;
  vec3 c = mix(mix(c1, c2, a), c3, smoothstep(.4, 1., b));
  c += pow(1. - abs(vNv.z), 2.5) * .35;
  vec2 g = abs(fract(vUv * grid - .5) - .5) / fwidth(vUv * grid);
  float l = 1. - min(min(g.x, g.y), 1.);
  gl_FragColor = vec4(mix(c, vec3(1., .88, .55), l * .6), 1.);
}`;

export const PALETAS = {
  dmp: ['#1d63ff', '#19d3c5', '#8cf06a'],
  sw: ['#7a2bff', '#ff4f9a', '#ffa23a'],
};

function material(paleta, grid) {
  return new THREE.ShaderMaterial({
    vertexShader: VS, fragmentShader: FS,
    uniforms: {
      c1: { value: new THREE.Color(paleta[0]) }, c2: { value: new THREE.Color(paleta[1]) },
      c3: { value: new THREE.Color(paleta[2]) }, grid: { value: new THREE.Vector2(...grid) }
    },
  });
}

// Mano DERECHA vista desde el dorso, con los ejes del sensor pegado al dorso:
//   +X → meñique · +Y → punta de los dedos · +Z → sale del dorso (hacia quien mira).
// Dedos en postura fija: solo representa la orientación global.
// Caja con bordes redondeados: empuja cada vértice fuera de una caja interior y recalcula la normal.
function cajaRedonda(w, h, d, r) {
  const g = new THREE.BoxGeometry(w, h, d, 10, 10, 4), p = g.attributes.position, n = g.attributes.normal;
  const hi = [w / 2 - r[0], h / 2 - r[1], d / 2 - r[2]], v = new THREE.Vector3();
  for (let i = 0; i < p.count; i++) {
    v.fromBufferAttribute(p, i);
    const c = new THREE.Vector3(...v.toArray().map((x, k) => Math.max(-hi[k], Math.min(hi[k], x))));
    const u = v.clone().sub(c).normalize();
    n.setXYZ(i, ...new THREE.Vector3(u.x / r[0], u.y / r[1], u.z / r[2]).normalize().toArray());
    p.setXYZ(i, c.x + u.x * r[0], c.y + u.y * r[1], c.z + u.z * r[2]);
  }
  return g;
}

export function crearMano(paleta) {
  const raiz = new THREE.Group();

  const add = (padre, geo, grid, pos) => {
    const m = new THREE.Mesh(geo, material(paleta, grid));
    m.position.copy(pos);
    padre.add(m);
    return m;
  };

  // Palma: +Y hacia los dedos, -Z hacia la palma.
  add(
    raiz,
    cajaRedonda(1.7, 1.9, .5, [.3, .3, .2]),
    [10, 10],
    new THREE.Vector3(0, 0, 0)
  );

  // Muñeca, debajo de la palma.
  add(
    raiz,
    new THREE.CylinderGeometry(.5, .6, 1.3, 14, 5, false),
    [14, 5],
    new THREE.Vector3(0, -1.5, 0)
  );

  // Dedos ordenados desde el pulgar (-X) hasta el meñique (+X).
  // x, y, ángulo, radio, longitudes de falanges.
  const dedos = [
    [-.62, .95,  0.03, .17, [.50, .36, .28]], // índice
    [-.20, .95,  0.00, .17, [.58, .40, .30]], // medio
    [ .22, .95, -0.03, .16, [.54, .38, .28]], // anular
    [ .62, .90, -0.08, .14, [.42, .30, .24]], // meñique
  ];

  for (const [x, y, ang, r, falanges] of dedos) {
    const base = new THREE.Group();
    base.position.set(x, y, 0);
    base.rotation.z = ang;
    raiz.add(base);

    let padre = base;

    falanges.forEach((largo, i) => {
      const art = new THREE.Group();

      // Flexión hacia la palma (-Z).
      // Rotación positiva alrededor de X lleva +Y hacia +Z;
      // por eso usamos ángulos negativos.
      art.rotation.x = i === 0 ? -0.05 : -0.20;
      padre.add(art);

      add(
        art,
        new THREE.CapsuleGeometry(
          r * (1 - i * .08),
          largo,
          4,
          12
        ),
        [12, 6],
        new THREE.Vector3(0, largo / 2 + r * .5, 0)
      );

      const sig = new THREE.Group();
      sig.position.y = largo + r * 1.3;
      art.add(sig);
      padre = sig;
    });
  }

  // Pulgar: nace del lateral -X y se abre hacia ese mismo lado.
  const pulgar = new THREE.Group();
  pulgar.position.set(-.85, -.35, 0);
  pulgar.rotation.z = 0.85;
  raiz.add(pulgar);

  const falangesPulgar = [.48, .36];

  let padrePulgar = pulgar;

  falangesPulgar.forEach((largo, i) => {
    const art = new THREE.Group();
    art.rotation.x = i === 0 ? -0.08 : -0.15;
    padrePulgar.add(art);

    add(
      art,
      new THREE.CapsuleGeometry(
        .19 * (1 - i * .1),
        largo,
        4,
        12
      ),
      [12, 6],
      new THREE.Vector3(0, largo / 2 + .08, 0)
    );

    const sig = new THREE.Group();
    sig.position.y = largo + .25;
    art.add(sig);
    padrePulgar = sig;
  });

  return raiz;
}
