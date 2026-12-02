# Tor SOCKS5 + HTTP proxy in a container (and Kubernetes)

Tor (SOCKS5 on 9050) and Privoxy (HTTP on 8118, forwarding to Tor) in one small Ubuntu 24.04 image.
CI (.github/workflows/docker-test.yml) builds the image on a GitHub-hosted runner and verifies that traffic really exits through Tor.

## Build and run
```
docker build -t torproxy .
# reachable only from this host:
docker run -d --name torproxy -e TOR_LISTEN=0.0.0.0 -p 127.0.0.1:9050:9050 -p 127.0.0.1:8118:8118 torproxy
docker logs -f torproxy        # wait for "Bootstrapped 100%"
```
There is no published image for this version: build it yourself or push it to your own registry.

Test:
```
curl --socks5-hostname 127.0.0.1:9050 https://check.torproject.org/api/ip      # {"IsTor":true,...}
curl -x http://127.0.0.1:8118 https://check.torproject.org/api/ip
```

## Security notes
* The container runs as the unprivileged debian-tor user.
* By default both listeners bind to 127.0.0.1 inside the container. To reach them from outside (docker run -p, a Kubernetes Service) set TOR_LISTEN=0.0.0.0.
  Anyone who can reach that port can then use you as an open proxy, so publish on 127.0.0.1 (as above) or restrict access with a NetworkPolicy.
* Tor warns about a public SocksPort when TOR_LISTEN=0.0.0.0. That is expected in this mode.
* A HEALTHCHECK confirms that traffic exits through Tor (IsTor: true). The first check is delayed to allow the bootstrap (about 10 s to 2 min).

## Kubernetes
```
kubectl apply -f - <<YAML
apiVersion: apps/v1
kind: Deployment
metadata:
  name: torproxy
  labels:
    app: torproxy
spec:
  replicas: 3
  selector:
    matchLabels:
      app: torproxy
  template:
    metadata:
      labels:
        app: torproxy
    spec:
      containers:
      - name: torproxy
        image: <your-registry>/torproxy:0.2
        env:
        - name: TOR_LISTEN
          value: "0.0.0.0"
        ports:
        - containerPort: 9050
        readinessProbe:
          exec:
            command: ["sh", "-c", "curl -sf --max-time 15 --socks5-hostname 127.0.0.1:9050 https://check.torproject.org/api/ip | grep -q '\"IsTor\":true'"]
          initialDelaySeconds: 20
          periodSeconds: 30
        securityContext:
          allowPrivilegeEscalation: false
          capabilities:
            drop: ["ALL"]
---
apiVersion: v1
kind: Service
metadata:
  name: torproxy-clusterip
spec:
  ports:
  - port: 9050
    protocol: TCP
    targetPort: 9050
  selector:
    app: torproxy
YAML
```
Test from another pod (also works from other namespaces via torproxy-clusterip.default.svc.cluster.local):
```
kubectl run -it --rm --image curlimages/curl debug -- curl -v --socks5-hostname torproxy-clusterip:9050 https://check.torproject.org/api/ip
```
Add a NetworkPolicy that only allows the pods that need the proxy to reach port 9050. The manifest above is not tested in CI, only the image is.

## Tor on a plain GitHub Actions runner
.github/actions/tor is a reusable composite action that installs Tor, waits for the bootstrap and outputs a local SOCKS5 proxy. tor-proof.yml shows it in use.
