"""refreshes the shared end poses of a fighter, so that parallel checks do not each solve them. usage: poses.py who"""
import sys, importlib
an = importlib.import_module(sys.argv[1] + '_anim'); d = an.POSES.load(); print(sorted(map(str, d)))
