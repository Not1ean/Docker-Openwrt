FROM debian:bookworm

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y \
    build-essential clang flex bison g++ gawk gcc-multilib g++-multilib \
    gettext git libncurses-dev libssl-dev python3-distutils python3 \
    python3-setuptools python3-dev swig \
    rsync unzip zlib1g-dev file wget ca-certificates \
    libelf-dev ccache


ENV FORCE_UNSAFE_CONFIGURE=1
ENV REVISION=custom
ENV SOURCE_DATE_EPOCH=1700000000


# Создаём рабочую директорию
WORKDIR /vendor

COPY build.sh /build.sh

RUN git config --global --add safe.directory '*'

# Используется bash по умолчанию
CMD ["/bin/bash"]
