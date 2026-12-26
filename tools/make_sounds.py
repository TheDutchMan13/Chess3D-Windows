import numpy as np,wave,os
SR=44100;rng=np.random.default_rng(4);OUT=os.path.join(os.path.dirname(__file__),'..','sounds')
def tap(modes,noise,nd,L=.5):
    t=np.arange(int(SR*L))/SR
    x=sum(a*np.sin(2*np.pi*f*t+i)*np.exp(-t/d) for i,(f,a,d) in enumerate(modes))
    n=rng.normal(size=t.size);n=np.convolve(n,np.ones(6)/6,'same')
    return (x+noise*n*np.exp(-t/nd))*np.clip(t/.0008,0,1)
def save(n,x,g=.7):
    x=x/np.abs(x).max()*g
    with wave.open(f'{OUT}/{n}.wav','wb') as w:
        w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes((x*32767).astype('<i2').tobytes())
def two(a,b,gap):
    o=np.zeros(int(SR*gap)+max(len(a),len(b)));o[:len(a)]+=a*.7;o[int(SR*gap):int(SR*gap)+len(b)]+=b;return o
W=lambda k:tap([(190*k,1,.030),(430*k,.8,.022),(1050*k,.45,.012),(2100*k,.2,.006)],1.1,.006)
G=lambda k:tap([(330*k,.6,.02),(2350*k,.5,.09),(3820*k,.32,.07),(6100*k,.16,.04)],.7,.004,.7)
for n,f in(('wood',W),('glass',G)):
    save(n+'_move',f(1));save(n+'_capture',two(f(1.25),f(.88),.085),.85)
def bell(f,d,L):
    t=np.arange(int(SR*L))/SR
    return sum(a*np.sin(2*np.pi*f*k*t)*np.exp(-t*k/d) for k,a in((1,1),(2,.4),(3,.15)))*np.clip(t/.004,0,1)
save('check',two(bell(660,.18,.7),bell(880,.2,.7),.09),.4)
x=np.zeros(SR*2)
for i,f in enumerate((392,494,587,784)):
    b=bell(f,.5,1.4);s=int(i*.13*SR);x[s:s+len(b)]+=b
save('end',x,.45)
