from prometheus_client import start_http_server, Counter
import logging

SUCCESS_DELIVERIES = Counter('num_success_deliveries', 'Number of Successful Deliveries')
FAIL_DELIVERIES = Counter('num_failed_deliveries', 'Number of Failed Deliveries')

def start_metrics_server(port=9002):

        logging.error(f"starting metrics server {port}")
        start_http_server(port)
        logging.error("after starting metrics server")