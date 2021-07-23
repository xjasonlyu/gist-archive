import os
import sys
import logging
from concurrent import futures
from google.cloud import vision

IMAGE_EXT = ('.jpg', '.jpeg', '.png')

logging.basicConfig(level=logging.INFO)


def concurrentMap(fn, *args, timeout=None, max_workers=None):
    with futures.ThreadPoolExecutor(max_workers=max_workers) as executor:
        return tuple(executor.map(fn, *args, timeout=timeout))


def detect_text(path: str) -> str:
    """Detects text in the file."""
    with open(path, 'rb') as image_file:
        content = image_file.read()
    image = vision.Image(content=content)

    client = vision.ImageAnnotatorClient()
    response = client.text_detection(image=image)

    if response.error.message:
        raise Exception(
            '{}\nFor more info on error messages, check: '
            'https://cloud.google.com/apis/design/errors'.format(
                response.error.message))
    return response.full_text_annotation.text


def do(path: str):
    if os.path.isdir(path):
        logging.info('Ignore directory: {}'.format(path))
        return

    ext = os.path.splitext(path)[-1]
    if ext not in IMAGE_EXT:
        logging.info('Ignore non-image file: {}'.format(path))
        return

    filename = os.path.splitext(path)[0]+'.txt'
    if os.path.exists(filename):
        logging.info('Ignore detected image: {}'.format(path))
        return

    text = detect_text(path)
    logging.info('Detect image: {}: {}'.format(path, repr(text)))

    # save text to file
    with open(filename, 'w') as f:
        f.write(text)


def main():
    if len(sys.argv) != 2:
        print('Usage: python3 {} <image_dir>'.format(os.path.basename(__file__)))
        sys.exit(1)

    image_dir = sys.argv[1]
    items = [os.path.join(image_dir, i) for i in os.listdir(image_dir)]
    items.sort()

    _ = concurrentMap(do, items, max_workers=2)


if __name__ == '__main__':
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(0)
