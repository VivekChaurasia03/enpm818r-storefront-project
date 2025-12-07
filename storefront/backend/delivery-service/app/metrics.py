from prometheus_client import start_http_server, Counter
import logging

SUCCESS_DELIVERIES = Counter('num_success_deliveries', 'Number of Successful Deliveries')
FAIL_DELIVERIES = Counter('num_failed_deliveries', 'Number of Failed Deliveries')

def start_metrics_server(port=9002):
    try:
        logging.error(f"starting metrics server {port}")
        start_http_server(port)
        logging.error("after starting metrics server")
    except OSError as e:
        if e.errno == errno.EADDRINUSE:
            logging.warning(f"Port {port} already in use. Metrics server not started.")
        else:
            logging.error(f"Unexpected error starting metrics server: {e}")
            raise