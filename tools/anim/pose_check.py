# Reads a person's pose from a picture, offline, with the model bundled in MediaPipe.
#   python -I pose_check.py <picture> <out picture with skeleton>
import sys, cv2, mediapipe as mp
picture, out = sys.argv[1:3]
image = cv2.imread(picture)
with mp.solutions.pose.Pose(static_image_mode=True, model_complexity=1) as pose:
    result = pose.process(cv2.cvtColor(image, cv2.COLOR_BGR2RGB))
assert result.pose_landmarks, "no person found"
mp.solutions.drawing_utils.draw_landmarks(image, result.pose_landmarks, mp.solutions.pose.POSE_CONNECTIONS)
cv2.imwrite(out, image)
print("POSE OK points:", len(result.pose_world_landmarks.landmark))
