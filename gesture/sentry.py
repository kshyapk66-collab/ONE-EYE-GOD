# ONE EYE GOD face sentry: presence watch through the webcam, only when the owner turns it on.
# It counts faces locally with OpenCV's bundled Haar cascade. No photo is saved, nothing leaves
# the PC, and no face template is made: it knows "one face is here", never who it is.
#   one face           -> all good, owner is at the PC
#   no face / 2+ faces -> warning countdown on the preview, then the PC locks
# The preview window stays on screen the whole time, so the camera is never a secret.
# Usage: sentry.py check | sentry.py watch [away_seconds] [warn_seconds]
import sys, time

def cascade():
    import cv2, os
    path = os.path.join(cv2.data.haarcascades, "haarcascade_frontalface_default.xml")
    return cv2.CascadeClassifier(path)

def faces(det, frame):
    import cv2
    gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
    gray = cv2.equalizeHist(gray)
    found = det.detectMultiScale(gray, scaleFactor=1.15, minNeighbors=6, minSize=(70, 70))
    return [] if found is None else list(found)

def open_cam():
    import cv2
    cap = cv2.VideoCapture(0, cv2.CAP_DSHOW)
    return cap if cap.isOpened() else None

def check():
    cap = open_cam()
    if cap is None:
        print("NO_CAMERA"); return 2
    det, seen = cascade(), 0
    for _ in range(30):
        ok, frame = cap.read()
        if ok and len(faces(det, frame)) == 1:
            seen += 1
        time.sleep(0.1)
    cap.release()
    print("FACE_OK" if seen >= 5 else "NO_FACE")
    return 0 if seen >= 5 else 3

def lock_pc():
    import ctypes
    ctypes.windll.user32.LockWorkStation()

def watch(away=20, warn=15):
    import cv2
    cap = open_cam()
    if cap is None:
        print("NO_CAMERA", flush=True); return 2
    det = cascade()
    bad_since = None
    print("WATCHING", flush=True)
    while True:
        ok, frame = cap.read()
        if not ok:
            time.sleep(0.2); continue
        found = faces(det, frame)
        good = len(found) == 1
        now = time.time()
        if good:
            bad_since = None
        elif bad_since is None:
            bad_since = now
        for (x, y, w, h) in found:
            cv2.rectangle(frame, (x, y), (x + w, y + h), (0, 200, 255) if good else (0, 0, 255), 2)
        label = "ONE EYE GOD SENTRY: owner at PC" if good else "ONE EYE GOD SENTRY: watching"
        colour = (0, 220, 120) if good else (0, 180, 255)
        if bad_since is not None:
            left = away + warn - (now - bad_since)
            if now - bad_since >= away:
                label = "WARNING: PC locks in %d seconds - come back or press Q" % max(0, int(left) + 1)
                colour = (0, 0, 255)
            if left <= 0:
                print("LOCKING", flush=True)
                cap.release(); cv2.destroyAllWindows()
                lock_pc()
                return 0
        cv2.putText(frame, label, (12, 32), cv2.FONT_HERSHEY_SIMPLEX, 0.7, colour, 2)
        cv2.putText(frame, "Camera on - sentry watch. Q = stop", (12, frame.shape[0] - 14),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.55, (200, 200, 200), 1)
        cv2.imshow("ONE EYE GOD Sentry", frame)
        if cv2.waitKey(120) & 0xFF in (ord("q"), 27):
            print("STOPPED", flush=True)
            break
    cap.release(); cv2.destroyAllWindows()
    return 0

if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "check"
    if cmd == "watch":
        away = int(sys.argv[2]) if len(sys.argv) > 2 else 20
        warn = int(sys.argv[3]) if len(sys.argv) > 3 else 15
        sys.exit(watch(max(5, min(away, 300)), max(5, min(warn, 120))))
    sys.exit(check())
