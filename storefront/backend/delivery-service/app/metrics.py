from prometheus_client import start_http_server, Counter, Gauge
import logging

SUCCESS_DELIVERIES = Counter('num_success_deliveries', 'Number of Successful Deliveries')
FAIL_DELIVERIES = Counter('num_failed_deliveries', 'Number of Failed Deliveries')

LAST_DELIVERY_ID = Gauge("last_delivery_id", "Last Delivery ID")
SEC_DELIVERY_ID = Gauge("sec_last_delivery_id", "Second Last Delivery ID")
THIRD_DELIVERY_ID = Gauge("third_last_delivery_id", "Third Last Delivery ID")

def start_metrics_server(port=9003):

        logging.error(f"starting metrics server {port}")
        start_http_server(port)
        logging.error("after starting metrics server")