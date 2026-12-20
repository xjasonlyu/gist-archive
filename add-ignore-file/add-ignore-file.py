#!/usr/bin/env python3

import os
import sys


def touch(filename):
    with open(filename, 'w') as f:
        pass


def find_dot_folder(folder):
    for root, dirs, files in os.walk(folder):
        if not dirs:
            continue
        for d in dirs:
            if d.startswith('.'):
                yield os.path.join(root, d)


def add_ignore_file(folder):
    _ignore = '.ignore'
    for d in find_dot_folder(folder):
        filename = os.path.join(d, _ignore)
        # continue if already exists
        if os.path.exists(filename):
            continue
        # print & touch
        print(filename)
        touch(filename)


def main():
    # default
    folder = '.'

    # get arguments
    if len(sys.argv) > 1:
        folder = sys.argv[1]

    add_ignore_file(folder)


if __name__ == '__main__':
    main()
