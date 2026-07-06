FROM grafana/grafana:11.1.0

# Copy pre-built dashboards
COPY dashboards/ /var/lib/grafana/dashboards/

# Copy datasource provisioning
COPY datasources.yml /etc/grafana/provisioning/datasources/datasources.yml
COPY dashboard-provider.yml /etc/grafana/provisioning/dashboards/dashboard-provider.yml

EXPOSE 3000
