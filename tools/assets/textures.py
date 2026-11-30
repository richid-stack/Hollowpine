import numpy as np, sys, random
from PIL import Image, ImageDraw, ImageFilter
out = sys.argv[1]; N = 1024
def fbm(beta, seed):
    r = np.random.default_rng(seed)
    f = np.fft.fft2(r.standard_normal((N, N)))
    kx = np.fft.fftfreq(N)[None, :]; ky = np.fft.fftfreq(N)[:, None]
    k = np.sqrt(kx*kx + ky*ky); k[0, 0] = 1
    a = np.real(np.fft.ifft2(f * k**(-beta)))
    lo, hi = np.percentile(a, [0.5, 99.5])
    return np.clip((a-lo)/(hi-lo), 0, 1)
def save(a, name): Image.fromarray((np.clip(a, 0, 1)*255).astype(np.uint8)).save(f"{out}/{name}.png")
def ramp(t, stops):
    xs = [s[0] for s in stops]
    return np.stack([np.interp(t, xs, [s[1][c]/255 for s in stops]) for c in range(3)], -1)
def normal(h, s):
    dx = (np.roll(h, -1, 1)-np.roll(h, 1, 1))*s; dy = (np.roll(h, -1, 0)-np.roll(h, 1, 0))*s
    n = np.stack([-dx, dy, np.ones_like(h)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n*0.5+0.5
# rock
big, fine, patch = fbm(1.9, 1), fbm(1.0, 2), fbm(2.2, 3)
crack = 1-np.clip(1-np.abs(fbm(1.8, 4)-0.5)*14, 0, 1)*0.8
h = (big*0.6+fine*0.4)*crack
alb = ramp(np.clip(big*0.55+fine*0.45, 0, 1), [(0,(48,46,43)),(0.5,(106,101,93)),(1,(160,153,141))])*(0.6+0.4*crack[...,None])
moss = np.clip((patch-0.58)*5, 0, 1)[..., None]
alb = alb*(1-moss) + ramp(fine, [(0,(34,48,14)),(1,(92,110,36))])*moss
save(alb, "rock_a"); save(normal(h, 9), "rock_n")
# ground
g, f2, p = fbm(1.6, 5), fbm(0.7, 6), fbm(2.0, 7)
dirt = ramp(g*0.5+f2*0.5, [(0,(30,22,14)),(0.5,(78,58,37)),(1,(128,104,70))])
grs = ramp(g*0.4+f2*0.6, [(0,(18,30,8)),(0.5,(52,72,22)),(1,(112,120,48))])
m = np.clip((p-0.42)*3.2, 0, 1)[..., None]
save(dirt*(1-m)+grs*m, "ground_a"); save(normal(g*0.4+f2*0.6, 6), "ground_n")
# bark
x = np.linspace(0, 1, N, endpoint=False); wob = fbm(2.0, 8)
ridge = np.abs(np.sin((x[None, :]*14 + wob*0.7)*np.pi))**0.45
bh = ridge*0.45 + fbm(1.1, 9)*0.35 + fbm(1.7, 12)*0.2
save(ramp(bh, [(0,(24,16,10)),(0.6,(74,52,36)),(1,(126,100,76))]), "bark_a"); save(normal(bh, 12), "bark_n")
# alpha cards
random.seed(3)
def card(name, draw_fn, size=(512, 512)):
    im = Image.new("RGBA", (size[0]*2, size[1]*2), (40, 62, 22, 0))
    draw_fn(ImageDraw.Draw(im), im.size)
    im.resize(size, Image.LANCZOS).save(f"{out}/{name}.png")
def needles(d, s):
    W, H = s
    d.line([(0, H/2), (W*0.96, H/2)], fill=(52, 36, 20, 255), width=12)
    for i in range(46):
        t = i/46; bx = W*(0.02+0.94*t); L = H*0.46*(1-t*0.75)
        for side in (-1, 1):
            ex, ey = bx+L*0.55+random.uniform(-15, 15), H/2+side*L*random.uniform(0.75, 1.0)
            d.line([(bx, H/2), (ex, ey)], fill=(50, 40, 20, 255), width=4)
            for j in range(26):
                u = j/26; px, py = bx+(ex-bx)*u, H/2+(ey-H/2)*u
                c = (random.randint(28, 66), random.randint(58, 104), random.randint(18, 42), 255)
                for sg in (-1, 1):
                    d.line([(px, py), (px+random.uniform(18, 46), py+sg*random.uniform(8, 38))], fill=c, width=5)
def grass(d, s):
    W, H = s
    for i in range(46):
        bx = random.uniform(W*0.2, W*0.8); tx = bx+random.uniform(-W*0.28, W*0.28); ty = random.uniform(H*0.04, H*0.6); w = random.uniform(9, 20)
        c = random.choice([(74,104,30),(104,128,40),(138,134,62),(60,88,26)])
        mx = (bx+tx)/2 + random.uniform(-40, 40); my = (H+ty)/2 - 40
        d.polygon([(bx-w, H), (mx-w*0.5, my), (tx, ty), (mx+w*0.5, my), (bx+w, H)], fill=c+(255,))
card("needles", needles); card("grass", grass)
print("textures done")
