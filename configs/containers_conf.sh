#!/bin/bash

mkdir -p /etc/containers

echo  '''
unqualified-search-registries = ["docker.io"]
[[registry]]
prefix = "docker.io"
location = "docker.io"
insecure=false
[[registry]]
location="ghcr.io"
insecure=false
''' >> /etc/containers/registries.conf