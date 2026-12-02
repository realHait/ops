#!/bin/bash

mkdir -p /etc/main

echo '''
[General]
AlwaysRandomizeAddress=true
EnableNetworkConfiguration=true
Hidden=true

[Network]
EnableIPv6=false
'''  > /etc/main/iwd.conf