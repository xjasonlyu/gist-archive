import os
import re
import sys
import hashlib
import shutil
from urllib.parse import urljoin
import requests

image_ext = (".tiff", ".jpeg", ".jpg", ".gif", ".png")
video_ext = (".mp4", ".wmv", ".avi", ".rm", ".rmvb", ".m4v",
             ".ogg", ".mkv", ".flv", ".mov", ".3gp", ".ts", ".mpg")
sub_ext = (".srt", ".ass", ".ssa")

mt_server = os.environ["MT_SERVER"]
mt_token = os.environ["MT_TOKEN"]


def search_movie(name: str) -> dict:
    with requests.get(
            url=urljoin(mt_server, '/v1/movies/search'),
            params={
                'q': name,
            }, headers={
                'Authorization': f'Bearer {mt_token}'
            }) as r:
        r.raise_for_status()
        movie: dict = results['data'][0] if 'data' in (
            results := r.json()) and len(results['data']) else None

    _provider: str = movie['provider']
    _id: str = movie['id']

    with requests.get(
            url=urljoin(mt_server, f'/v1/movies/{_provider}/{_id}'),
            params={
                'lazy': True,
            }, headers={
                'Authorization': f'Bearer {mt_token}'
            }) as r:
        r.raise_for_status()
        movie = results['data'] if 'data' in (results := r.json()) else None

    if _provider.upper() in ("DUGA", "FANZA", "GETCHU", "MGS", "PCOLLE"):
        with requests.get(
                url=urljoin(mt_server, '/v1/movies/search'),
                params={
                    'q': _id,
                    'provider': "AVBASE",
                }, headers={
                    'Authorization': f'Bearer {mt_token}'
                }) as r:
            # r.raise_for_status()
            if 'data' not in (results := r.json()) or not len(results['data']):
                print(f"Movie not found on AVBASE: {_id}")
            elif len(results['data']) > 1:
                print(f"Multiple movies found on AVBASE: {_id}")
            else:
                print(f"Replace movie actors for {_id}")
                movie['actors'] = first['actors'] if (
                    first := results['data'][0]).get('actors') else movie['actors']

    return movie


def organize_video(filename: str, subtitles: dict[str, set[str]] = {}):
    if not os.path.isabs(filename):
        filename = os.path.abspath(filename)
    _dir = os.path.dirname(filename)
    _file = os.path.basename(filename)
    _name, _ext = os.path.splitext(_file)

    # always uppercase
    _name = _name.upper()

    if _ext in sub_ext:
        print(f'subtitle found: {_file}')
        sub = _name.split('.')[0]
        subtitles.setdefault(sub, set())
        subtitles[sub].add(_file)
        return

    if _ext not in video_ext:
        raise Exception(f'not a video file: {_file}')

    print(f'process video: {_file}')

    info = search_movie(_name)
    _provider = info['provider']
    _id = info['id']

    with requests.get(url=urljoin(mt_server, f'/v1/images/backdrop/{_provider}/{_id}')) as r:
        r.raise_for_status()
        cover_image = hashlib.sha1(_file.encode(
            'utf-8')).hexdigest()[:8] + '.jpg'
        with open(cover_image, 'wb') as f:
            f.write(r.content)
        print(f'create cover image of {_file}: {cover_image}')

    video_dir = re.sub(r'[-_]cd\d+$', '', _name, flags=re.IGNORECASE)

    if not os.path.exists(video_dir):
        os.mkdir(video_dir)

    shutil.move(cover_image, video_dir)
    print(f'move cover image to folder {video_dir}: {cover_image}')

    shutil.move(_file, video_dir)
    print(f'move movie to folder {video_dir}: {_file}')

    for sub in subtitles.get(_name, []):
        shutil.move(sub, video_dir)
        print(f'move subtitle to folder {video_dir}: {sub}')

    actor = a[0] if len(a := info['actors']) else ''

    if not actor:
        raise Exception(f'not actor found for video: {_file}')

    actor_dir = actor

    if not os.path.exists(actor_dir):
        os.mkdir(actor_dir)

    shutil.move(video_dir, actor_dir)
    print(f'move movie folder to actor folder: {video_dir} => {actor_dir}')


def main():
    if len(sys.argv) != 2:
        print(f'Usage: python3 {__file__} <folder>')
        sys.exit(0)

    if not os.path.exists(folder := sys.argv[1]):
        print(f'folder dose not exists: {folder}')
    else:
        os.chdir(folder)

    subtitles: dict[str, set[str]] = {}

    for filename in sorted(
            os.listdir('.'),
            key=lambda f: (os.path.splitext(f)[-1] in video_ext, f)):
        if not os.path.exists(filename):
            continue
        if os.path.isdir(filename):
            continue
        try:
            organize_video(filename, subtitles=subtitles)
        except Exception as e:
            print(e)


if __name__ == '__main__':
    main()
