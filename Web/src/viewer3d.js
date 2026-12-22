// 3D-Vorschau mit WebGL: mit der Maus drehen, mit dem Mausrad zoomen, Doppelklick setzt zurück.

const VERTEX = `#version 300 es
in vec3 position;
in vec3 normal;
uniform mat4 projection;
uniform mat3 rotation;
uniform float distance;
out vec3 viewNormal;
out vec3 viewPosition;
void main() {
  viewNormal = rotation * normal;
  viewPosition = rotation * position - vec3(0.0, 0.0, distance);
  gl_Position = projection * vec4(viewPosition, 1.0);
}`;

const FRAGMENT = `#version 300 es
precision highp float;
in vec3 viewNormal;
in vec3 viewPosition;
out vec4 color;
void main() {
  vec3 n = normalize(viewNormal);
  if (!gl_FrontFacing) n = -n;
  vec3 light = normalize(vec3(0.48, 0.56, 0.68)); // schräg von oben: Relief wird sichtbar
  float diffuse = max(dot(n, light), 0.0);
  float shine = pow(max(dot(n, normalize(light - normalize(viewPosition))), 0.0), 40.0) * 0.12;
  color = vec4(vec3(0.96) * (0.3 + 0.75 * diffuse) + shine, 1.0);
}`;

const FIELD_OF_VIEW = (35 * Math.PI) / 180;
const CLAMP = (v, lo, hi) => Math.min(hi, Math.max(lo, v));

export class Viewer3D {
  #canvas;
  #gl;
  #program;
  #vertexArray;
  #buffers;
  #indexCount = 0;
  #size = null;
  #yaw = 0;
  #pitch = 0;
  #zoom = 1;
  #pending = false;

  constructor(canvas) {
    this.#canvas = canvas;
    const gl = canvas.getContext("webgl2", { antialias: true, alpha: true, preserveDrawingBuffer: true });
    if (!gl) throw new Error("Die 3D-Ansicht braucht WebGL 2.");
    this.#gl = gl;
    this.#setUp();
    canvas.addEventListener("webglcontextlost", (e) => e.preventDefault());

    canvas.addEventListener("pointerdown", (e) => canvas.setPointerCapture(e.pointerId));
    canvas.addEventListener("pointermove", (e) => {
      if (!canvas.hasPointerCapture(e.pointerId)) return;
      this.#yaw += e.movementX * 0.008;
      this.#pitch = CLAMP(this.#pitch + e.movementY * 0.008, -1.55, 1.55);
      this.render();
    });
    canvas.addEventListener("wheel", (e) => {
      e.preventDefault();
      this.#zoom = CLAMP(this.#zoom * Math.exp(e.deltaY * 0.001), 0.15, 4);
      this.render();
    }, { passive: false });
    canvas.addEventListener("dblclick", () => this.reset());
    new ResizeObserver(() => this.render()).observe(canvas);
  }

  #setUp() {
    const gl = this.#gl;
    const program = gl.createProgram();
    for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]]) {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
      gl.attachShader(program, shader);
    }
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
    this.#program = program;

    this.#vertexArray = gl.createVertexArray();
    gl.bindVertexArray(this.#vertexArray);
    this.#buffers = { position: gl.createBuffer(), normal: gl.createBuffer(), index: gl.createBuffer() };
    for (const name of ["position", "normal"]) {
      const location = gl.getAttribLocation(program, name);
      gl.bindBuffer(gl.ARRAY_BUFFER, this.#buffers[name]);
      gl.enableVertexAttribArray(location);
      gl.vertexAttribPointer(location, 3, gl.FLOAT, false, 0, 0);
    }
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, this.#buffers.index);
  }

  /** @param {{vertices: ArrayBuffer, normals: ArrayBuffer, triangles: ArrayBuffer}} mesh Modell mit Y nach oben */
  setMesh(mesh) {
    const gl = this.#gl;
    const points = new Float32Array(mesh.vertices);
    const lo = [Infinity, Infinity, Infinity];
    const hi = [-Infinity, -Infinity, -Infinity];
    for (let i = 0; i < points.length; i++) {
      const axis = i % 3;
      if (points[i] < lo[axis]) lo[axis] = points[i];
      if (points[i] > hi[axis]) hi[axis] = points[i];
    }
    const size = hi.map((v, axis) => v - lo[axis]);
    const changed = !this.#size || size.some((v, axis) => Math.abs(v - this.#size[axis]) > 0.5);
    this.#size = size;

    gl.bindVertexArray(this.#vertexArray);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.#buffers.position);
    gl.bufferData(gl.ARRAY_BUFFER, points, gl.STATIC_DRAW);
    gl.bindBuffer(gl.ARRAY_BUFFER, this.#buffers.normal);
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(mesh.normals), gl.STATIC_DRAW);
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint32Array(mesh.triangles), gl.STATIC_DRAW);
    this.#indexCount = mesh.triangles.byteLength / 4;
    if (changed) this.reset();
    else this.render();
  }

  reset() {
    // Lampen leicht von oben zeigen, flache Bilder von vorn
    const deep = this.#size && this.#size[2] > 20;
    this.#yaw = deep ? 0.5 : 0;
    this.#pitch = deep ? 0.35 : 0;
    this.#zoom = 1;
    this.render();
  }

  render() {
    if (this.#pending) return;
    this.#pending = true;
    requestAnimationFrame(() => {
      this.#pending = false;
      this.#draw();
    });
  }

  #draw() {
    const gl = this.#gl;
    const canvas = this.#canvas;
    const width = Math.round(canvas.clientWidth * devicePixelRatio);
    const height = Math.round(canvas.clientHeight * devicePixelRatio);
    if (!width || !height) return;
    if (canvas.width !== width || canvas.height !== height) {
      canvas.width = width;
      canvas.height = height;
    }
    gl.viewport(0, 0, width, height);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    if (!this.#indexCount) return;

    const aspect = width / height;
    const focal = 1 / Math.tan(FIELD_OF_VIEW / 2);
    // So weit weg, dass das Modell in jeder Drehung ins Fenster passt
    const radius = Math.hypot(...this.#size) / 2;
    const distance = ((radius * focal * 1.08) / Math.min(1, aspect)) * this.#zoom + radius * 0.2;
    const near = Math.max(1, distance - radius * 1.5);
    const far = distance + radius * 1.5;
    const projection = [
      focal / aspect, 0, 0, 0,
      0, focal, 0, 0,
      0, 0, (far + near) / (near - far), -1,
      0, 0, (2 * far * near) / (near - far), 0,
    ];
    const [cy, sy, cp, sp] = [Math.cos(this.#yaw), Math.sin(this.#yaw), Math.cos(this.#pitch), Math.sin(this.#pitch)];
    const rotation = [cy, sp * sy, -cp * sy, 0, cp, sp, sy, -sp * cy, cp * cy];

    gl.enable(gl.DEPTH_TEST);
    gl.useProgram(this.#program);
    gl.uniformMatrix4fv(gl.getUniformLocation(this.#program, "projection"), false, projection);
    gl.uniformMatrix3fv(gl.getUniformLocation(this.#program, "rotation"), false, rotation);
    gl.uniform1f(gl.getUniformLocation(this.#program, "distance"), distance);
    gl.bindVertexArray(this.#vertexArray);
    gl.drawElements(gl.TRIANGLES, this.#indexCount, gl.UNSIGNED_INT, 0);
  }
}
