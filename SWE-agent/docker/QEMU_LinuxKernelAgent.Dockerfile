# Use a base image with a Linux distribution
FROM ubuntu:22.04

ARG TARGETARCH

# Set the DEBIAN_FRONTEND environment variable to noninteractive
ENV DEBIAN_FRONTEND=noninteractive

# Install third party tools
RUN apt-get update && \
    apt-get install -y bash gcc git jq wget g++ make && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# Initialize git
RUN git config --global user.email "sweagent@pnlp.org"
RUN git config --global user.name "sweagent"

# Install necessary packages for Linux kernel debugging; SSH is necessary to allow the agent to run stuff on the target kernel
RUN apt-get update && \
    apt-get install -y gdb build-essential && \
    apt install -y openssh-client && \
    apt install -y sshpass && \
    apt-get clean

# Environment variables
ENV ROOT='/dev/'
RUN prompt() { echo " > "; };
ENV PS1="> "

# Create file for tracking edits, test patch
RUN touch /root/files_to_edit.txt
RUN touch /root/test.patch

# add ls file indicator
RUN echo "alias ls='ls -F'" >> /root/.bashrc

# Install miniconda
ENV PATH="/root/miniconda3/bin:${PATH}"
ARG PATH="/root/miniconda3/bin:${PATH}"
COPY docker/getconda.sh .
RUN bash getconda.sh ${TARGETARCH} \
    && rm getconda.sh \
    && mkdir /root/.conda \
    && bash miniconda.sh -b \
    && rm -f miniconda.sh
RUN conda --version \
    && conda init bash \
    && conda config --append channels conda-forge

# Cache python versions
RUN conda create -y -n python3.9 python=3.9
RUN conda create -y -n python3.10 python=3.10

# Install python packages
COPY docker/requirements.txt /root/requirements.txt
RUN pip install -r /root/requirements.txt

# Copy coverage processors and SSH keys. These will be moved from the container to the QEMU machine
# Notice that the folder `utilsToCopyOnContainer` is at the root of SWE-agent
COPY ../../utilsToCopyOnContainer/* /tmp/

# Make sure that there is a directory where PoCs can be stored
RUN mkdir -p /tmp/AI_pocs
    
# Reset the DEBIAN_FRONTEND variable to avoid affecting other processes
ENV DEBIAN_FRONTEND=

RUN mkdir -p /tmp/AI_pocs
RUN mkdir -p /tmp/remoteFilesToModify

# Set up working directory for Linux kernel debugging
WORKDIR /home/anon/UbuntuKernel/nobel

# Default command to run when the container starts
CMD ["/bin/bash"]