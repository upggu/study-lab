FROM python:3.13.11-slim-bookworm
ARG EMULATOR_VERSION=1.0.1109
RUN arch="$(dpkg --print-architecture)" && \
    python -c 'import sys, urllib.request; urllib.request.urlretrieve(sys.argv[1], "/tmp/emulator.deb")' "https://downloads.aws.com/aws-emulator/packages/aws-emulator/LTS/aws-emulator_${EMULATOR_VERSION}-1_${arch}.deb" && \
    dpkg -i /tmp/emulator.deb && rm /tmp/emulator.deb
RUN pip install --no-cache-dir boto3==1.42.0 && useradd -m learner
WORKDIR /home/learner
COPY lab.py photo.svg ./
USER learner
ENV EMULATOR_TELEMETRY=off
ENTRYPOINT ["aws-emulator"]
