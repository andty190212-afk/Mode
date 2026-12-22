"""order of the demo video"""
S = lambda *q, **k: dict(seq=list(q), **k)
SHOW = [S(('Idle', 1.5)), S(('Walk_Start', 1), ('Walk', 2), ('Walk_Stop', 1), views=('q', 's', 'b')), S(('Turn_Left', 2)), S(('Turn_Right', 2)), S(('Swipe_1', 1)), S(('Swipe_2', 1)), S(('Swipe_3', 1)), S(('Pierce', 1)), S(('Poison_Breath', 1)), S(('Poison_Slam', 1)), S(('Poison_Spray', 1)), S(('Roar', 1)), S(('Hit', 1), hold=.5), S(('Death', 1), hold=1.2)]
