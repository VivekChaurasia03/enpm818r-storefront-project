from prometheus_client import start_http_server, Counter

SUCCESS_DELIVERIES = Counter('num success_deliveries', 'Number of Successful Deliveries')
FAIL_DELIVERIES = Counter('num failed_deliveries', 'Number of Failed Deliveries')

def start_metrics_server(port=5002):
    start_http_server(port)