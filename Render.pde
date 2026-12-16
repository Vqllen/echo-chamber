void render3D() {
  float fwdX = sin(pyaw) * cos(ppitch);
  float fwdY = sin(ppitch);
  float fwdZ = -cos(pyaw) * cos(ppitch);

  float shake = state == 4 ? 2.5 : 0;
  float amp = state == 4 ? 0 : bobAmp;
  float sway = sin(bobPhase) * 1.7 * amp;                       // side to side, once per two steps
  float bob  = sin(bobPhase * 2) * 3.2 * amp + sin(frameCount * 0.03) * 0.25;  // up/down each step, plus breathing
  float roll = sin(bobPhase) * 0.035 * amp;
  float cx0 = px + cos(pyaw) * sway + random(-shake, shake);
  float cz0 = pz + sin(pyaw) * sway;
  float cy0 = EYE_H + crouchH * CROUCH_DROP + bob + random(-shake, shake);
  // up vector rolled about the view direction (Rodrigues, view is unit length)
  float upX = -fwdZ * sin(roll), upY = cos(roll), upZ = fwdX * sin(roll);  // roll is tiny, so the first-order form is enough

  perspective(PI / 3.0, width / (float)height, 1.0, 3000);
  camera(cx0, cy0, cz0,
         cx0 + fwdX * 100, cy0 + fwdY * 100, cz0 + fwdZ * 100,
         upX, upY, upZ);
  noStroke();

  gatherLights();
  // When it is near, your lantern stutters
  lanternK = (fear > 0.4 && random(1) < fear * 0.25) ? 0.3 : 1.0 + sin(frameCount * 0.21) * 0.03;

  // Which tiles are worth drawing: near you, in front of you, or lit by something
  boolean[] vis = new boolean[GW * GH];
  for (int j = 0; j < GH; j++) for (int i = 0; i < GW; i++) {
    float cx = (i + 0.5) * CELL - px, cz = (j + 0.5) * CELL - pz;
    float d = sqrt(cx * cx + cz * cz);
    boolean front = cx * sin(pyaw) - cz * cos(pyaw) > -CELL * 1.5;
    vis[j * GW + i] = front && (d < CELL * 7.5 || litGrid[j * GW + i] > 0.02 || nearLight((i + 0.5) * CELL, (j + 0.5) * CELL));
  }

  // Stone walls, each face facing into an open tile, with a low ledge along its foot
  beginShape(QUADS);
  texture(tWall);
  for (int j = 1; j < GH - 1; j++) for (int i = 1; i < GW - 1; i++) {
    int k = j * GW + i;
    if (wallGrid[k] == 1 || !vis[k]) continue;
    float x0 = i * CELL, z0 = j * CELL, x1 = x0 + CELL, z1 = z0 + CELL;
    if (wallGrid[k - GW] == 1) wallFace(x0, z0, x1, z0, 0, 1, litGrid[k - GW]);   // north
    if (wallGrid[k + GW] == 1) wallFace(x1, z1, x0, z1, 0, -1, litGrid[k + GW]);  // south
    if (wallGrid[k - 1] == 1)  wallFace(x0, z1, x0, z0, 1, 0, litGrid[k - 1]);    // west
    if (wallGrid[k + 1] == 1)  wallFace(x1, z0, x1, z1, -1, 0, litGrid[k + 1]);   // east
  }
  // the pillars and rubble share the stone
  for (float[] r : rocks) if (vis[tileOf(r[0], r[1])]) drawRock(r);
  endShape();

  // Floors: flagstones in the corridors, old checker tiles in the rooms; plank ceilings over both
  for (int pass = 0; pass < 3; pass++) {
    beginShape(QUADS);
    texture(pass == 0 ? tFloor : pass == 1 ? tTiles : tCeil);
    for (int j = 1; j < GH - 1; j++) for (int i = 1; i < GW - 1; i++) {
      int k = j * GW + i;
      if (wallGrid[k] == 1 || !vis[k]) continue;
      boolean room = inRoom((i + 0.5) * CELL, (j + 0.5) * CELL);
      float x0 = i * CELL, z0 = j * CELL;
      if (pass == 0 && !room) surf(x0, WALL_H, z0, CELL, 0, 0, 0, 0, CELL, 0, -1, 0, i, j, 1, 1, litGrid[k], 3);
      if (pass == 1 && room)  surf(x0, WALL_H, z0, CELL, 0, 0, 0, 0, CELL, 0, -1, 0, i, j, 1, 1, litGrid[k], 3);
      if (pass == 2)          surf(x0, 0, z0, CELL, 0, 0, 0, 0, CELL, 0, 1, 0, i, j, 1, 1, litGrid[k], 3);
    }
    endShape();
  }

  // Timber: corridor supports and the exit hatch
  beginShape(QUADS);
  texture(tWood);
  for (int[] s : supports) if (vis[s[1] * GW + s[0]]) drawSupport(s);
  drawHatchWood();
  endShape();

  drawCandles();
  drawHatchGlow();

  for (float[] s : shards) {
    float sb = shardGlow(s);
    if (sb < 0.01) continue;
    pushMatrix();
    translate(s[0], WALL_H - 24 + sin(frameCount * 0.05) * 3, s[1]);
    rotateY(frameCount * 0.03);
    drawCrystal(sb);
    popMatrix();
  }

  for (float[] t : thrown) {
    int c = shade(t[0], t[1], t[2], 0, -1, 0, 0);
    fill(red(c) * 0.55, green(c) * 0.55, blue(c) * 0.55);
    pushMatrix();
    translate(t[0], t[1], t[2]);
    rotateY(t[0] * 0.2);
    rotateX(t[2] * 0.2);
    scale(1, 0.75, 1.2);
    sphereDetail(4);      // a few facets: a rough low-poly pebble
    sphere(1.8);
    sphereDetail(30);
    popMatrix();
  }
  noTint();

  // What the ping saw: a frozen afterimage. The real one has already moved.
  if (eLit > 0.01) drawStalker(elx, elz, eLit, eLit, elPhase);

  // The real one: its eyes in the dark when close, and its body when it walks through candlelight
  float edist = dist(px, pz, ex, ez);
  float cl = candleLight(ex, ez);
  if (state == 4) drawStalker(ex, ez, max(0.35, cl), 1, cPhase);  // dark silhouette, only the eyes burn
  else if (edist < CELL * 3 && frameCount % 140 > 7) drawStalker(ex, ez, cl, map(edist, CELL * 3, CELL, 0.05, 1), cPhase);
  else if (cl > 0.04) drawStalker(ex, ez, cl, 0, cPhase);

}

// ------------------------------------------------------------
//  Lighting: per-vertex, like the old consoles did it
// ------------------------------------------------------------
final float SONAR_BAND = 26;   // how thick the ping's bright wavefront is
final float LANTERN_R = CELL * 2.6;
float lanternK = 1;
float[] lights = new float[16 * 7];   // x, y, z, radius, r, g, b
int nLights = 0;

void addLight(float x, float y, float z, float rad, float r, float g, float b) {
  if (nLights >= 16) return;
  int o = nLights++ * 7;
  lights[o] = x; lights[o + 1] = y; lights[o + 2] = z; lights[o + 3] = rad;
  lights[o + 4] = r; lights[o + 5] = g; lights[o + 6] = b;
}

void gatherLights() {
  nLights = 0;
  for (float[] c : candles) {
    float fl = 0.85 + 0.15 * noise(c[0] * 0.1, frameCount * 0.08);
    addLight(c[0], WALL_H - 16, c[1], CELL * 2.0, 1.3 * fl, 0.7 * fl, 0.32 * fl);
  }
  if (collected == shardsNeeded) addLight(gx, WALL_H - 10, gz, CELL * 1.8, 0.35, 1.0, 0.55);
  for (float[] s : shards) {
    float sb = shardGlow(s);
    if (sb > 0.05) addLight(s[0], WALL_H - 24, s[1], CELL * 0.9, 0.3 * sb, 0.7 * sb, 1.0 * sb);
  }
}

boolean nearLight(float x, float z) {
  for (int i = 0; i < nLights; i++) {
    int o = i * 7;
    if (dist(x, z, lights[o], lights[o + 2]) < lights[o + 3] + CELL) return true;
  }
  return false;
}

float candleLight(float x, float z) {
  float b = 0;
  for (float[] c : candles) b += 0.9 * sq(max(0, 1 - dist(x, z, c[0], c[1]) / (CELL * 2.0)));
  return min(1, b);
}

float shardGlow(float[] s) {
  return max(s[2], map(constrain(dist(px, pz, s[0], s[1]), CELL, CELL * 2), CELL, CELL * 2, 0.8, 0));
}

// The light reaching a point with normal n, as a tint; `lit` is how much the sonar wave lit it
int shade(float x, float y, float z, float nx, float ny, float nz, float lit) {
  float lx = px - x, ly = EYE_H - 6 - y, lz = pz - z;
  float d = sqrt(lx * lx + ly * ly + lz * lz) + 0.001;
  float lam = max(0.4, (nx * lx + ny * ly + nz * lz) / d);
  float a = sq(max(0, 1 - d / LANTERN_R)) * lanternK * 1.6 * lam;
  float r = a, g = a * 0.8, b = a * 0.6;
  for (int i = 0; i < nLights; i++) {
    int o = i * 7;
    float qx = lights[o] - x, qy = lights[o + 1] - y, qz = lights[o + 2] - z;
    float q = sqrt(qx * qx + qy * qy + qz * qz) + 0.001;
    if (q > lights[o + 3]) continue;
    float f = sq(1 - q / lights[o + 3]) * max(0.2, (nx * qx + ny * qy + nz * qz) / q);
    r += f * lights[o + 4]; g += f * lights[o + 5]; b += f * lights[o + 6];
  }
  // The ping's wavefront: a bright band sweeping outward over every surface, fading as it travels
  if (sonarActive) {
    float wx = x - sonarX, wy = y - EYE_H, wz = z - sonarZ;
    float off = sqrt(wx * wx + wy * wy + wz * wz) - sonarR;
    if (off > -SONAR_BAND && off < SONAR_BAND * 0.35) {
      float w = off < 0 ? 1 + off / SONAR_BAND : 1 - off / (SONAR_BAND * 0.35);   // sharp leading edge, soft tail
      w = w * w * (1 - 0.7 * sonarR / SONAR_MAX);
      r += w * 0.5; g += w * 1.7; b += w * 2.6;
    }
  }
  float amb = 0.09 * max(0, 1 - d / (CELL * 7));    // the dark eats everything past a few cells
  r += amb + lit * 0.45; g += amb + lit * 0.75; b += amb * 1.3 + lit * 1.1;
  g *= 1 - 0.35 * fear; b *= 1 - 0.45 * fear;       // it near: the light goes sick and red
  return color(min(255, r * 255), min(255, g * 255), min(255, b * 255));
}

// A grid of n x n quads from o along u and v, texture repeating in world units (u0,v0 + a*us, b*vs)
int[] shadeBuf = new int[64];
void surf(float ox, float oy, float oz, float ux, float uy, float uz, float vx, float vy, float vz,
          float nx, float ny, float nz, float u0, float v0, float us, float vs, float lit, int n) {
  for (int b = 0; b <= n; b++) for (int a = 0; a <= n; a++) {
    float fa = a / (float)n, fb = b / (float)n;
    shadeBuf[b * (n + 1) + a] = shade(ox + ux * fa + vx * fb, oy + uy * fa + vy * fb, oz + uz * fa + vz * fb, nx, ny, nz, lit);
  }
  for (int b = 0; b < n; b++) for (int a = 0; a < n; a++) {
    for (int c = 0; c < 4; c++) {
      int aa = a + (c == 1 || c == 2 ? 1 : 0), bb = b + (c >= 2 ? 1 : 0);
      float fa = aa / (float)n, fb = bb / (float)n;
      tint(shadeBuf[bb * (n + 1) + aa]);
      vertex(ox + ux * fa + vx * fb, oy + uy * fa + vy * fb, oz + uz * fa + vz * fb, u0 + fa * us, v0 + fb * vs);
    }
  }
}

// One wall face from (xa,za) to (xb,zb), facing (nx,nz), with a 6-high ledge standing 3 out from its foot
void wallFace(float xa, float za, float xb, float zb, float nx, float nz, float lit) {
  float ux = xb - xa, uz = zb - za;
  float u0 = (abs(ux) > 0 ? min(xa, xb) : min(za, zb)) / CELL;
  float us = (ux + uz) / CELL;   // keep the bricks continuous along a run of walls
  if (us < 0) u0 += 1;
  surf(xa, 0, za, ux, 0, uz, 0, WALL_H - 6, 0, nx, 0, nz, u0, 0, us, (WALL_H - 6) / CELL, lit, 3);
  float ox = nx * 3, oz = nz * 3;
  surf(xa + ox, WALL_H - 6, za + oz, ux, 0, uz, 0, 6, 0, nx, 0, nz, u0, 0.9, us, 0.1, lit * 0.8, 2);  // ledge front
  surf(xa, WALL_H - 6, za, ux, 0, uz, ox, 0, oz, 0, -1, 0, u0, 0.85, us, 0.05, lit * 0.8, 2);           // ledge top
}

int tileOf(float x, float z) {
  return constrain(int(z / CELL), 0, GH - 1) * GW + constrain(int(x / CELL), 0, GW - 1);
}

// ------------------------------------------------------------
//  Props, placed once per maze
// ------------------------------------------------------------
ArrayList<int[]> supports = new ArrayList<int[]>();      // {i, j, axis}: 0 = walls east/west, 1 = north/south
ArrayList<float[]> rocks = new ArrayList<float[]>();     // {x, z, 6 jittered radii...}
ArrayList<float[]> candles = new ArrayList<float[]>();   // {x, z}

void placeProps() {
  supports.clear(); rocks.clear(); candles.clear();
  for (int j = 1; j < GH - 1; j++) for (int i = 1; i < GW - 1; i++) {
    int k = j * GW + i;
    if (wallGrid[k] == 1 || (i == 1 && j == 1)) continue;
    float cx = (i + 0.5) * CELL, cz = (j + 0.5) * CELL;
    if (inRoom(cx, cz)) continue;
    boolean ew = wallGrid[k - 1] == 1 && wallGrid[k + 1] == 1 && wallGrid[k - GW] == 0 && wallGrid[k + GW] == 0;
    boolean ns = wallGrid[k - GW] == 1 && wallGrid[k + GW] == 1 && wallGrid[k - 1] == 0 && wallGrid[k + 1] == 0;
    if ((ew || ns) && random(1) < 0.35) supports.add(new int[]{i, j, ew ? 0 : 1});
    // rubble against a wall
    int[][] dirs = {{0, -1}, {0, 1}, {-1, 0}, {1, 0}};
    for (int[] d : dirs) {
      if (wallGrid[k + d[1] * GW + d[0]] == 0 || random(1) > 0.22) continue;
      float along = random(-0.35, 0.35) * CELL;
      float rx = cx + d[0] * (CELL / 2 - 9) + (d[0] == 0 ? along : 0);
      float rz = cz + d[1] * (CELL / 2 - 9) + (d[1] == 0 ? along : 0);
      float[] r = new float[10];
      r[0] = rx; r[1] = rz; r[2] = random(TWO_PI);
      for (int q = 3; q < 9; q++) r[q] = random(2.5, 6);
      r[9] = 1;   // one loose stone to pick up
      rocks.add(r);
    }
  }
  // candles on the floor along the walls of every room
  for (int[] r : rooms) {
    int placed = 0;
    for (int t = 0; t < 40 && placed < 3; t++) {
      int i = int(random(r[0], r[2] + 1)), j = int(random(r[1], r[3] + 1));
      int k = j * GW + i;
      if (wallGrid[k] == 1) continue;
      float cx = (i + 0.5) * CELL, cz = (j + 0.5) * CELL;
      if (wallGrid[k - 1] == 1) cx -= CELL / 2 - 10; else if (wallGrid[k + 1] == 1) cx += CELL / 2 - 10;
      else if (wallGrid[k - GW] == 1) cz -= CELL / 2 - 10; else if (wallGrid[k + GW] == 1) cz += CELL / 2 - 10;
      else continue;
      boolean close = false;
      for (float[] c : candles) if (dist(c[0], c[1], cx, cz) < CELL) close = true;
      if (close) continue;
      candles.add(new float[]{cx, cz});
      placed++;
    }
  }
}

float woodLit = 0;   // how much the sonar wave lit the timber being drawn

// A box of timber from (x0,y0,z0) to (x1,y1,z1); y grows downward, so y0 is its top
void woodBox(float x0, float y0, float z0, float x1, float y1, float z1) {
  float w = x1 - x0, h = y1 - y0, d = z1 - z0;
  float tu = max(w, d) / 30, tv = h / 30;
  surf(x0, y0, z1, w, 0, 0, 0, h, 0, 0, 0, 1, 0, 0, w / 30, tv, woodLit, 1);    // front (+z)
  surf(x1, y0, z0, -w, 0, 0, 0, h, 0, 0, 0, -1, 0, 0, w / 30, tv, woodLit, 1);  // back
  surf(x0, y0, z0, 0, 0, d, 0, h, 0, -1, 0, 0, 0, 0, d / 30, tv, woodLit, 1);   // left
  surf(x1, y0, z1, 0, 0, -d, 0, h, 0, 1, 0, 0, 0, 0, d / 30, tv, woodLit, 1);   // right
  surf(x0, y1, z0, w, 0, 0, 0, 0, d, 0, 1, 0, 0, 0, tu, d / 30, woodLit, 1);    // underside (y1 is the lower face)
  surf(x0, y0, z0, w, 0, 0, 0, 0, d, 0, -1, 0, 0, 0, tu, d / 30, woodLit, 1);   // top
}

void drawSupport(int[] s) {
  float x0 = s[0] * CELL, z0 = s[1] * CELL, c = CELL / 2.0;
  woodLit = litGrid[s[1] * GW + s[0]];
  if (s[2] == 0) {   // walls east and west: posts against them, beam across x
    woodBox(x0, 0, z0 + c - 3, x0 + 6, WALL_H, z0 + c + 3);
    woodBox(x0 + CELL - 6, 0, z0 + c - 3, x0 + CELL, WALL_H, z0 + c + 3);
    woodBox(x0, 0, z0 + c - 4, x0 + CELL, 8, z0 + c + 4);
  } else {
    woodBox(x0 + c - 3, 0, z0, x0 + c + 3, WALL_H, z0 + 6);
    woodBox(x0 + c - 3, 0, z0 + CELL - 6, x0 + c + 3, WALL_H, z0 + CELL);
    woodBox(x0 + c - 4, 0, z0, x0 + c + 4, 8, z0 + CELL);
  }
}

// A rock: a squashed octahedron with jittered radii, flat-shaded
void drawRock(float[] r) {
  float[][] v = new float[6][];
  float c = cos(r[2]), s = sin(r[2]);
  float[][] dir = {{1, 0, 0}, {-1, 0, 0}, {0, 0, 1}, {0, 0, -1}, {0, -1, 0}, {0, 1, 0}};
  for (int q = 0; q < 6; q++) {
    float rad = r[3 + q] * (q == 4 ? 0.7 : 1);
    float dx = dir[q][0] * rad, dz = dir[q][2] * rad;
    v[q] = new float[]{r[0] + dx * c - dz * s, WALL_H + dir[q][1] * rad + (q == 5 ? -rad + 1 : 0), r[1] + dx * s + dz * c};
  }
  int[][] tri = {{0, 2, 4}, {2, 1, 4}, {1, 3, 4}, {3, 0, 4}};   // the top half; the bottom is in the floor
  for (int[] t : tri) {
    float[] a = v[t[0]], b = v[t[1]], e = v[t[2]];
    float ax = b[0] - a[0], ay = b[1] - a[1], az = b[2] - a[2], bx = e[0] - a[0], by = e[1] - a[1], bz = e[2] - a[2];
    float nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx;
    float nl = sqrt(nx * nx + ny * ny + nz * nz) + 0.001;
    if (ny > 0) { nx = -nx; ny = -ny; nz = -nz; }   // face up and out
    tint(shade((a[0] + b[0] + e[0]) / 3, (a[1] + b[1] + e[1]) / 3, (a[2] + b[2] + e[2]) / 3, nx / nl, ny / nl, nz / nl, litGrid[tileOf(r[0], r[1])]));
    // drawn as a degenerate quad so it can share the stone batch
    vertex(a[0], a[1], a[2], a[0] / 20, a[2] / 20);
    vertex(b[0], b[1], b[2], b[0] / 20, b[2] / 20);
    vertex(e[0], e[1], e[2], e[0] / 20 + 0.1, e[2] / 20);
    vertex(e[0], e[1], e[2], e[0] / 20, e[2] / 20 + 0.1);
  }
}

void drawCandles() {
  for (float[] c : candles) {
    float[][] sticks = {{0, 0, 14}, {4, 2, 9}, {-3, 3, 6}};
    for (float[] st : sticks) {
      float x = c[0] + st[0], z = c[1] + st[1], h = st[2];
      pushMatrix();
      translate(x, WALL_H - h / 2, z);
      fill(shade(x, WALL_H - h, z, 0, -1, 0, 0) & 0xffeee6cc);   // wax: whatever light falls on it
      box(2.4, h, 2.4);
      popMatrix();
      // the flame: a small diamond, always facing you, added on top of what is behind it
      pushMatrix();
      translate(x, WALL_H - h - 2.2, z);
      rotateY(atan2(px - x, pz - z));
      blendMode(ADD);
      float fl = 0.8 + 0.2 * noise(x, frameCount * 0.2);
      fill(255 * fl, 170 * fl, 60 * fl);
      beginShape();
      vertex(0, -3.2 * fl, 0); vertex(1.1, 0, 0); vertex(0, 1.2, 0); vertex(-1.1, 0, 0);
      endShape(CLOSE);
      blendMode(BLEND);
      popMatrix();
    }
  }
}

// The exit: a wooden trapdoor in the floor. Shut while locked; thrown open, with light coming up, once you have every shard.
void drawHatchWood() {
  float s = 18;
  if (collected < shardsNeeded) {
    surf(gx - s, WALL_H - 0.6, gz - s, 2 * s, 0, 0, 0, 0, 2 * s, 0, -1, 0, 0, 0, 1.2, 1.2, gLit, 2);
  } else {   // the lid, standing up on its hinge at the far edge
    surf(gx - s, WALL_H, gz - s, 2 * s, 0, 0, 0, -2 * s * 0.6, -2 * s * 0.8, 0, 0.8, 0.6, 0, 0, 1.2, 1.2, gLit, 2);  // thrown back past upright
  }
  // the frame around the hole
  woodLit = gLit;
  woodBox(gx - s - 3, WALL_H - 1.5, gz - s - 3, gx + s + 3, WALL_H, gz - s);
  woodBox(gx - s - 3, WALL_H - 1.5, gz + s, gx + s + 3, WALL_H, gz + s + 3);
  woodBox(gx - s - 3, WALL_H - 1.5, gz - s, gx - s, WALL_H, gz + s);
  woodBox(gx + s, WALL_H - 1.5, gz - s, gx + s + 3, WALL_H, gz + s);
}

void drawHatchGlow() {
  if (collected < shardsNeeded) return;
  float s = 18;
  fill(0);                                   // the hole
  beginShape();
  vertex(gx - s, WALL_H - 0.3, gz - s); vertex(gx + s, WALL_H - 0.3, gz - s);
  vertex(gx + s, WALL_H - 0.3, gz + s); vertex(gx - s, WALL_H - 0.3, gz + s);
  endShape(CLOSE);
  // a shaft of pale green light rising out of it
  hint(DISABLE_DEPTH_MASK);
  blendMode(ADD);
  float p = 0.75 + 0.25 * sin(frameCount * 0.06);
  for (int q = 0; q < 4; q++) {
    float w = s * (1 - q * 0.2);
    fill(30 * p, 90 * p, 50 * p);
    beginShape(QUADS);
    vertex(gx - w, WALL_H, gz); vertex(gx + w, WALL_H, gz); vertex(gx + w * 0.6, 0, gz); vertex(gx - w * 0.6, 0, gz);
    vertex(gx, WALL_H, gz - w); vertex(gx, WALL_H, gz + w); vertex(gx, 0, gz + w * 0.6); vertex(gx, 0, gz - w * 0.6);
    endShape();
  }
  blendMode(BLEND);
  hint(ENABLE_DEPTH_MASK);
}

// A shard: a long eight-faced crystal, lit from inside
void drawCrystal(float sb) {
  float r = 4.5, h = 9;
  float[][] ring = new float[4][];
  for (int q = 0; q < 4; q++) ring[q] = new float[]{cos(q * HALF_PI) * r, 0, sin(q * HALF_PI) * r};
  beginShape(TRIANGLES);
  for (int q = 0; q < 4; q++) {
    float[] a = ring[q], b = ring[(q + 1) % 4];
    float facet = 0.65 + 0.35 * ((q % 2 == 0) ? 1 : 0.4);
    fill(120 * sb * facet, 200 * sb * facet, 255 * sb * facet);
    vertex(0, -h, 0); vertex(a[0], 0, a[2]); vertex(b[0], 0, b[2]);
    fill(60 * sb * facet, 120 * sb * facet, 200 * sb * facet);
    vertex(0, h * 0.7, 0); vertex(b[0], 0, b[2]); vertex(a[0], 0, a[2]);
  }
  endShape();
}
