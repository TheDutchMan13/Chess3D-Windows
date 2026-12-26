import chess,random,json
random.seed(7);o=open('/tmp/games.txt','w');from collections import Counter;C=Counter()
for i in range(150):
    b=chess.Board();S=[];U=[];res=''
    while True:
        if b.is_checkmate():res='checkmate'
        elif b.is_stalemate():res='stalemate'
        elif b.is_insufficient_material():res='material'
        elif b.is_repetition(3):res='repetition'
        elif b.halfmove_clock>=100:res='fifty'
        if res:break
        L=list(b.legal_moves);caps=[m for m in L if b.is_capture(m) or m.promotion]
        m=random.choice(caps if caps and random.random()<.5 else L);S.append(b.san(m));U.append(m.uci());b.push(m)
    C[res]+=1;o.write(json.dumps(dict(uci=U,san=' '.join(S),result=res))+'\n')
print(C)
