# Mock Best Buy

## Student Information
- **Name:** Your Full Name
- **Student ID:** 123456789
- **Course:** CST8915 - Fall 2025

---
 
## Overview

This project is a requested mock up of an online electronics retailler. Customers are able to browse 50 products across three main categories, filter by subcategory, add items to their cart and proceed to checkout. Employees are then able to view and process the orders through the store-admin page and either cancel or fulfil them. Inventory is managed through a database so that if a service ever shuts down, the stocks do not reset to their initial values.

The admin page also provides a dashboard which displays order activity, fulfilment times and sales by category. To achieve this, the application makes use of the operational data stored in the database as well as a separate stream of events that are processed through an Azure Stream Analytics job.

This proof of concept is made up of six services which are independently containerized and deployed to Azure Kubernetes Service. As this is a demonstration of the architecture and not a full retail implementation, it does not include customer accounts or real payment processing.

---

## Demo Video

🎥 [Watch Demo Video](https://youtu.be/biCFRZ09p4M)

---

## Repository Links & Images

| Component | Language / framework | Source code | Docker Hub image | Successful Actions run recorded |
|---|---|---|---|---|
| product-service | Rust / Actix Web | [Source](https://github.com/macl0379/product-service-L8/tree/final-project) | [Image tags](https://hub.docker.com/r/macl0379/product-service/tags) | [48910256732](https://github.com/macl0379/product-service-L8/actions/runs/48910256732) |
| order-service | JavaScript / Fastify | [Source](https://github.com/macl0379/order-service-L8/tree/final-project) | [Image tags](https://hub.docker.com/r/macl0379/order-service/tags) | [48897147547](https://github.com/macl0379/order-service-L8/actions/runs/48897147547) |
| makeline-service | Go | [Source](https://github.com/macl0379/makeline-service-L8/tree/final-project) | [Image tags](https://hub.docker.com/r/macl0379/makeline-service/tags) | [48906418798](https://github.com/macl0379/makeline-service-L8/actions/runs/48906418798) |
| analytics-service | Python / Flask | [Source](https://github.com/macl0379/analytics-service/tree/final-project) | [Image tags](https://hub.docker.com/r/macl0379/analytics-service/tags) | [48894620792](https://github.com/macl0379/analytics-service/actions/runs/48894620792) |
| store-front | Vue / Nginx | [Source](https://github.com/macl0379/store-front-L8/tree/final-project) | [Image tags](https://hub.docker.com/r/macl0379/store-front/tags) | [48912192140](https://github.com/macl0379/store-front-L8/actions/runs/48912192140) |
| store-admin | Vue / Nginx | [Source](https://github.com/macl0379/store-admin-L8/tree/final-project) | [Image tags](https://hub.docker.com/r/macl0379/store-admin/tags) | [48912289165](https://github.com/macl0379/store-admin-L8/actions/runs/48912289165) |

---

## Architecture and Cost

### Architecture Diagram

```mermaid
flowchart LR
    Customer([Customer])
    Employee([Employee])
    Manager([Store manager])
    GH[GitHub Actions]
    DH[Docker Hub]

    subgraph AKS["Azure Kubernetes Service — bestbuy namespace"]
        SF["Store-front<br/>Vue / Nginx"]
        SA["Store-admin<br/>Vue / Nginx"]
        P["Product-service<br/>Rust / Actix"]
        O["Order-service<br/>Node.js / Fastify"]
        M["Makeline-service<br/>Go"]
        A["Analytics-service<br/>Python / Flask"]
        C["ConfigMaps and Secrets"]
    end

    subgraph Managed["Azure managed services"]
        SB["Service Bus<br/>orders queue"]
        DB[("Cosmos DB for MongoDB<br/>products and orders")]
        EH["Event Hubs<br/>retail-events"]
        ASA["Azure Stream Analytics<br/>category revenue"]
        B[("Blob Storage<br/>analytics-output")]
    end

    Customer --> SF
    Employee --> SA
    Manager --> SA
    SF -->|Catalogue| P
    SF -->|Checkout| O
    O -->|Validate products and categories| P
    O -->|Order submitted| SB
    SB -->|Receive and settle| M
    M -->|Reserve / release inventory| P
    P -->|Catalogue and stock| DB
    M -->|Orders and status| DB
    SA -->|Orders and fulfilment| M
    SA -->|Category labels| P
    M -->|Fulfilled line-item events| EH
    EH --> ASA
    ASA -->|Completed windows| B
    B --> A
    SA -->|Revenue metrics| A
    C -.-> P
    C -.-> O
    C -.-> M
    C -.-> A
    GH -->|Test, build, push| DH
    GH -->|OIDC and deployment update| AKS
    DH -->|Pull commit-tagged images| AKS
```

### Azure Service Selection

#### Azure Kubernetes Service (AKS)

Azure Kubernetes Service was selected because it provides a managed environment for deploying and orchestrating independently developed microservices. By separating the application into individual deployments, each service can be updated or scaled based on its own workload without requiring the redeployment of the entire application.

An alternative would be Azure Container Apps, which would reduce the amount of infrastructure management required. AKS, however, provides greater control over networking, resource allocation, configuration and scaling. This flexibility would become more beneficial as the application grows and the workloads of individual services begin to differ.

#### Azure Cosmos DB for MongoDB

Azure Cosmos DB for MongoDB was selected because it provides a managed database that supports flexible document structures. In an electronics store, products belonging to different categories may require different attributes. A document-based database allows for these differences without requiring extensive changes to the database schema.

The use of serverless capacity also provides a cost-efficient solution for an application where the number of database requests may fluctuate throughout the day. An alternative would be a relational database such as Azure SQL Database, which would provide stronger relational constraints and support for transactions across multiple records. Cosmos DB was selected for its flexible data structure, managed infrastructure and ability to accommodate changing workloads.

#### Azure Service Bus

Azure Service Bus was selected to provide reliable asynchronous communication between services. In an online retailer, there may be periods where orders are being placed at a greater rate than employees or downstream services are able to process them. By placing these orders into a queue, the application can continue accepting orders without requiring each order to be processed immediately.

Service Bus also provides functionality for message settlement, retries and dead-letter queues, which are beneficial when dealing orders that may time out for a number of reasons and be left hanging

---

## Cost Estimate

- Canada Central region; CAD pay-as-you-go pricing before student credits and tax.
- 730 hours of operation per month; 10,000 orders per month for estimation only, not a tested load.
- Average three line items per order: up to 30,000 fulfilled events at approximately 1 KiB each (29.3 MiB payload before overhead).
- AKS Free control plane, one assumed Linux Standard_D4s_v5 node (4 vCPU, 16 GiB RAM), 128 GiB Standard SSD disk; one outbound public IP and Standard Load Balancer assumed.
- Cosmos DB RU-based serverless: 10 million RU per month, including catalogue requests, background polling, order writes and inventory operations; 2 GB data/index storage. These are planning allowances, not measurements.
- Service Bus Standard: under 1 million messaging operations per month including polling and retries, within included allowance.
- Event Hubs Basic: 1 TU, 30,000 ingress events. Stream Analytics Standard V2: assumed 1/3 SU V2; budgeted USD 0.11 per job-hour.
- Blob Storage: 1 GB Hot LRS with modest read/write/list transactions.
- Illustrative conversion: USD 1 = CAD 1.40; not a live exchange rate. Use actual CAD rates from the calculator for the final submission.
- Previous provisional estimate from December 12, 2026; verify the actual deployed region, SKUs, networking and current CAD regional prices before submitting. Disk, Blob, monitoring and ASA amounts are budgeting assumptions, not verified regional quotes.

| Azure resource / tier | Calculation (USD illustrative rates) | Estimated CAD/month | Pricing reference |
|---|---|---:|---|
| AKS Free control plane | USD 0 | $0.00 | [AKS](https://azure.microsoft.com/en-ca/pricing/details/kubernetes-service/) |
| Linux VM, Standard_D4s_v5 | 730 × USD 0.214 | $218.71 | [Virtual machines](https://azure.microsoft.com/en-ca/pricing/details/virtual-machines/linux/); [regional rate example](https://instances.usage.ai/azure/vm/Standard_D4s_v5/reserved) |
| Standard SSD OS disk, E10 | USD 10 budget including modest transactions | $14.00 | [Managed Disks](https://azure.microsoft.com/en-ca/pricing/details/managed-disks/) |
| Service Bus Standard | 730 × USD 0.0135; operations within included allowance | $13.80 | [Service Bus pricing details](https://learn.microsoft.com/en-us/azure/service-bus-messaging/service-bus-pricing-billing) |
| Cosmos DB Mongo serverless | 10 × USD 0.25 per million RU + 2 × USD 0.25/GB | $4.20 | [Cosmos DB serverless](https://azure.microsoft.com/en-ca/pricing/details/cosmos-db/serverless/); [Microsoft example calculation](https://learn.microsoft.com/en-us/azure/cosmos-db/plan-manage-costs) |
| Event Hubs Basic | 730 × USD 0.015 + 0.03 million × USD 0.028 | $15.33 | [Event Hubs](https://azure.microsoft.com/en-ca/pricing/details/event-hubs/); [ingress billing](https://learn.microsoft.com/en-us/troubleshoot/azure/azure-monitor/diagnostic-settings/data-flow/troubleshoot-data-export-pricing-problems); [East US illustrative TU rate](https://arif.works/wp-content/uploads/2025/12/Message.pdf#page=33) |
| Stream Analytics Standard V2 | 730 × USD 0.11 budget per job-hour | $112.42 | [Stream Analytics](https://azure.microsoft.com/en-ca/pricing/details/stream-analytics/); [Microsoft architecture pricing example](https://learn.microsoft.com/en-us/azure/architecture/reference-architectures/data/stream-processing-stream-analytics) |
| Blob Storage Hot LRS | USD 2 budget including operations | $2.80 | [Blob Storage](https://azure.microsoft.com/en-ca/pricing/details/storage/blobs/) |
| Standard Load Balancer | 730 × USD 0.025 + USD 0.50 data-processing allowance | $26.25 | [Load Balancer](https://azure.microsoft.com/en-ca/pricing/details/load-balancer/) |
| Standard public IPv4 | 730 × USD 0.005 | $5.11 | [IP addresses](https://azure.microsoft.com/en-ca/pricing/details/ip-addresses/) |
| Managed identity / federated CI | No additional identity licensing assumed for this use | $0.00 | [Managed identities overview](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/overview) |
| Monitoring / internet egress | USD 5 budget allowance | $7.00 | [Azure Monitor](https://azure.microsoft.com/en-ca/pricing/details/monitor/); [Bandwidth](https://azure.microsoft.com/en-ca/pricing/details/bandwidth/) |
| **Total estimated monthly cost** | | **$419.62 CAD** | |

*Estimates derived from ChatGPT and verified against available copst calculating tools*

Microsoft's published pricing examples and regional VM pricing information support several of these calculations. Other rates, particularly the Stream Analytics allocation, database pricing contingency, disks, storage and monitoring, are preliminary budgeting assumptions that require confirmation through the Azure Pricing Calculator

#### Cost Reduction Plan

The initial estimates have been made without historical performance data, resulting in the allocation of additional resources to reduce the likelihood of performance issues during the initial deployment.

Once the application has been operating for a period of time, Azure Monitor, Log Analytics and Azure Advisor could be used to determine the utilization of the individual resources. By comparing the resources being consumed against the resources that have been allocated, it would be possible to identify areas in which the cost of operating the application could be reduced.

### Work Flows

#### Customer Ordering & Employee Fulfillment

1. A customer browses the catalogue through store-front. Product-service loads product and inventory records from Cosmos DB for MongoDB.
2. At checkout, order-service validates the cart and retrieves authoritative product and category data. Browser-supplied prices are not trusted; item prices and totals are recorded in the order snapshot.
3. Order-service sends the order command to the Azure Service Bus `orders` queue and responds with HTTP 202 Accepted. This acknowledges submission, not successful fulfilment or guaranteed stock.
4. Makeline-service receives the message and persists the order in Cosmos DB before acknowledging the queue message.
5. Makeline coordinates inventory reservations with product-service. An order becomes pending after stock is reserved. If reservation fails because stock is unavailable, the order can be cancelled and any partial reservations released.
6. Employees use store-admin to transition eligible orders from pending to processing, and from processing to fulfilled. Cancellation releases reserved inventory.
7. A fulfilled order generates analytics events for its line items. Analytics processing does not need to complete before the employee can finish the order.

```mermaid
stateDiagram-v2
    [*] --> reserving: Queued order persisted
    reserving --> pending: Stock reserved
    reserving --> cancelled: Insufficient stock
    pending --> processing: Staff starts order
    pending --> cancelled: Staff cancels
    processing --> fulfilled: Staff completes order
    processing --> cancelled: Staff cancels
    fulfilled --> [*]
    cancelled --> [*]
```

#### Admin Dashboard

The admin dashboard draws analytics from two locations, managed analytics and operational analytics. The reason for separating them is that the information needed to process an order is not necessarily the same information that is needed to determine how the store is performing over a period of time.

##### Managed Analytics

The data for the managed analytics is generated by the makeline-service when an employee fulfils an order. Rather than tracking each event that occurs on the storefront, the events being collected for these analytics relate specifically to items that have been fulfilled. When the order status is changed to fulfilled, the status and the time at which it was fulfilled are stored in the orders collection in Cosmos DB. The order is also marked as awaiting publication.

The `events.go` script within the makeline-service retrieves these orders and creates one event for each product line within the order. The event contains the following information:

| Field | Description |
| --- | --- |
| `event_id` | Identifier created from the order ID and product ID |
| `event_type` | `order_item_fulfilled` |
| `timestamp` | Time at which the order was fulfilled |
| `order_id` | ID of the order |
| `product_id` | ID of the product |
| `category_id` | ID of the main category |
| `subcategory_id` | ID of the subcategory |
| `quantity` | Quantity of the product fulfilled |
| `line_total_cents` | Total value of the line item in cents |

These events are then sent to the `retail-events` Event Hub. Once the events have successfully been published, the pending marker on the order is removed. If there is an issue publishing the events, the order remains marked as awaiting publication and the publishing process is able to retry. The event IDs are kept the same so that identical events can be identified.

The events that are received by the Event Hub are used as the input of the Stream Analytics job. The initial portion of the query filters for the fulfilled item events and groups identical events within a tumbling window to reduce the possibility of calculating the same sale twice. The next portion of the query groups the events by the main category and calculates the combined revenue and quantity of items sold. The reference query uses one-minute tumbling windows. Once a window is completed, the results, containing the category ID, window end, revenue in cents and units sold, are sent to the `analytics-output` container within the Storage account.

When the dashboard is opened, the Vue frontend makes a call to the `/api/analytics/revenue` endpoint. This request is passed through Nginx to the `/revenue` endpoint of the Python Flask API. The `shop.py` script retrieves the JSON files from the storage account and combines the values from each completed window, avoiding the addition of identical repeated window results. The dashboard also retrieves the category information from the product-service so that the results are displayed by category name rather than ID. The revenue is stored in cents and converted to Canadian dollars for display.

By using Blob Storage for this portion of the analytics, the results remain available to the dashboard if the analytics-service is redeployed. There can be a delay between the order being fulfilled and the results appearing on the dashboard as the Stream Analytics job first needs to complete the window and publish the results.

##### Operational Analytics

The other portion of the dashboard makes use of the order information that is already being stored in Cosmos DB. When the dashboard requests `/api/orders`, the makeline-service retrieves the order records and returns them to the frontend. The Vue application then performs calculations on the returned information to display the following:

| Metric | Calculation |
| --- | --- |
| Total orders and order status | Count of the returned orders and number in each status |
| Fulfilment rate | Number of fulfilled orders divided by the total number of orders |
| Cancellation rate | Number of cancelled orders divided by the total number of orders |
| Average order value | Total subtotal of fulfilled orders divided by the number of fulfilled orders |
| Average fulfilment time | Average time between the creation and fulfilment of an order |
| Most popular product and top five products | Quantity of each product across fulfilled orders |
| High value orders | Fulfilled orders with a subtotal of $1,000 CAD or greater |
| Unique ordering guests | Number of different customer IDs found in the returned orders |
| Recent order activity | Order creation and status timestamps |
| Order activity over time | Number of orders created or fulfilled each day over the past seven days |

The operational side of the dashboard is based on a maximum of 200 of the most recent orders. This is sufficient to demonstrate the functionality, however, if the application were being used in a real retail setting, the retrieval and processing of these records would need to be modified to account for a much larger set of data. The category revenue calculated by Azure Stream Analytics is instead based on all completed windows available in the stored output. For this reason, the two sets of analytics should not be treated as if they are always based on the same number of orders.

The project does not currently collect website traffic or device information. To include these metrics, a separate stream of events would need to be generated by the storefront.

```mermaid
flowchart TD
    Employee["Employee fulfils order in Store Admin"] --> M["Makeline Service"]
    M -->|"Persist fulfilled status and analytics pending marker"| DB[("Azure Cosmos DB for MongoDB - orders")]
    DB -->|"Retrieve unpublished fulfilled orders"| Pub["Makeline event publisher - events.go"]
    Pub -->|"One JSON event per fulfilled line item"| EH["Azure Event Hubs - retail-events"]
    EH -->|"JSON event stream"| ASA["Azure Stream Analytics"]
    ASA -->|"Filter, deduplicate and group by event-time window"| Agg["Sum revenue and units by category"]
    Agg -->|"Completed JSON windows"| Blob[("Azure Blob Storage - analytics-output")]
    Blob -->|"Read JSON output"| Flask["Analytics Service - shop.py"]
    Flask -->|"GET /api/analytics/revenue"| Managed["Managed analytics - revenue and units"]
    
    DB -->|"Retrieve persisted order snapshots"| Queries["Makeline Service - order API"]
    Queries -->|"GET /api/orders"| Operational["Operational metrics calculated in Vue"]
    Product["Product Service"] -->|"GET /api/categories"| Names["Category labels"]
    Managed --> Dashboard["Store Admin - Manager Dashboard"]
    Operational --> Dashboard
    Names --> Dashboard
    Dashboard --> Revenue["Revenue, units and top category"]
    Dashboard --> Popular["Most popular products and average order value"]
    Dashboard --> Status["Order status, fulfilment rate and time"]
    Dashboard --> Activity["Recent order activity"]
```

---

## Deployment Instructions

### 1. Prerequisites

- Docker Desktop
- Git and GitHub CLI
- Azure CLI
- kubectl and kubelogin
- Python 3 and jq
- An Azure subscription with the required permissions to create resources and deploy to AKS.

The six application repositories should be cloned using the `final-project` branch alongside the central submission repository.

```text
final-local/
├── CST8915-Final/
├── product-service/
├── order-service/
├── makeline-service/
├── analytics-service/
├── store-front/
└── store-admin/
```

The Kubernetes manifests, configuration scripts and verification scripts are located in the central `CST8915-Final` repository.

### 2. Azure Resource Configuration

The following Azure resources need to be configured before deploying the application.

| Azure resource | Configuration |
|---|---|
| Azure Kubernetes Service | `k8s-cst8915-cluster` |
| Azure Cosmos DB for MongoDB | `bestbuy` database with product and order collections |
| Azure Service Bus | Standard tier, `orders` queue |
| Azure Event Hubs | Basic tier, 1 throughput unit, `retail-events` event hub |
| Azure Stream Analytics | Event Hubs input and Blob Storage output |
| Azure Storage Account | Standard GPv2, Hot, LRS, `analytics-output` container |

The Stream Analytics job should be configured with the project's analytics query and started before generating test orders. The Azure-managed services must also allow connections from the AKS cluster.

### 3. Environment Variables and Secrets

The connection strings are configured in the central repository's gitignored `.env` file. The secret configuration script uses these values to create Kubernetes Secrets which are referenced by the respective deployments.

| Variable | Source | Kubernetes Secret |
|---|---|---|
| `MONGO_URI` | Cosmos DB for MongoDB connection string | `product-secret` |
| `ORDER_DB_URI` | Mapped from `MONGO_URI` by the secret script | `makeline-secret` |
| `SERVICE_BUS_SEND_CONNECTION_STRING` | Service Bus queue Send policy | `order-secret` |
| `SERVICE_BUS_LISTEN_CONNECTION_STRING` | Service Bus queue Listen policy | `makeline-secret` |
| `EVENT_HUB_CONNECTION_STRING` | Event Hubs Send policy | `makeline-secret` |
| `AZURE_STORAGE_CONNECTION_STRING` | Storage account connection string | `analytics-secret` |

Non-sensitive application configuration is maintained within the Kubernetes ConfigMaps.

| Variable | Value | Application component |
|---|---|---|
| `MONGO_DATABASE` | `bestbuy` | product-service |
| `MONGO_PRODUCTS_COLLECTION` | `products` | product-service |
| `ORDER_DB_NAME` | `bestbuy` | makeline-service |
| `ORDER_QUEUE_NAME` | `orders` | order-service, makeline-service |
| `PRODUCT_SERVICE_URL` | `http://product-service:3002` | order-service, makeline-service |
| `EVENT_HUB_NAME` | `retail-events` | makeline-service |
| `ANALYTICS_CONTAINER` | `analytics-output` | analytics-service |

Use the actual names of the provisioned resources if they differ from the above values. Do not commit the `.env` file, connection strings, access tokens or populated Secret manifests to GitHub.

### 4. GitHub Actions Configuration

Each of the six independently deployable application repositories requires the following GitHub Actions secrets and variables.

**Repository secrets**

| Secret | Purpose |
|---|---|
| `DOCKER_USER` | Docker Hub username |
| `DOCKER_PASSWORD` | Docker Hub access token |
| `AZURE_CLIENT_ID` | Client ID of the identity assigned to the repository |
| `AZURE_TENANT_ID` | Microsoft Entra tenant ID |
| `AZURE_SUBSCRIPTION_ID` | Azure subscription ID |

**Repository variables**

| Variable | Value |
|---|---|
| `AKS_RESOURCE_GROUP` | Resource group containing the AKS cluster |
| `AKS_CLUSTER_NAME` | `k8s-cst8915-cluster` |
| `AKS_NAMESPACE` | `bestbuy` |
| `ENABLE_DEPLOYMENT` | `false` before initial bootstrap; `true` once the cluster is ready |

Each Azure identity needs a federated credential that trusts the corresponding GitHub repository and the `final-project` branch, along with the necessary permissions to obtain AKS credentials and deploy into the namespace.

### 5. Kubernetes Configuration

The application is deployed into the `bestbuy` namespace. The storefront and admin page are exposed using LoadBalancer Services, allowing the pages to be accessed through external IP addresses. The remaining application components maintain ClusterIP Services and are accessed through the internal Kubernetes network.

The Service configurations within `Deployment Files/` should use the following types and ports.

| Service | Type | Service port | Container target port |
|---|---|---:|---:|
| product-service | ClusterIP | 3002 | 3002 |
| order-service | ClusterIP | 3000 | 3000 |
| makeline-service | ClusterIP | 3001 | 3001 |
| analytics-service | ClusterIP | 8000 | 8000 |
| store-front | LoadBalancer | 80 | 8080 |
| store-admin | LoadBalancer | 80 | 8081 |

```mermaid
flowchart TD
    Customer[Customer] --> FrontIP[Storefront external IP]
    Staff[Employee or manager] --> AdminIP[Admin external IP]

    subgraph AKS[Azure Kubernetes Service - bestbuy namespace]
        FrontIP --> Front[Store-front - LoadBalancer]
        AdminIP --> Admin[Store-admin - LoadBalancer]
        Front --> Product[Product-service - ClusterIP]
        Front --> Order[Order-service - ClusterIP]
        Admin --> Product
        Admin --> Makeline[Makeline-service - ClusterIP]
        Admin --> Analytics[Analytics-service - ClusterIP]
        Order --> Product
        Makeline --> Product
    end
```

The frontend Service sections in the central repository should retain `type: LoadBalancer` so that future deployments do not revert them to ClusterIP.

### 6. Initial AKS Deployment

Authenticate to Azure and GitHub and connect to the AKS cluster.

```bash
az login
gh auth login

az aks get-credentials \
  --resource-group YOUR_RESOURCE_GROUP \
  --name k8s-cst8915-cluster \
  --overwrite-existing

kubectl config current-context
kubectl get nodes
```

Ensure that the cluster is running and the node is in a Ready state.

Before performing the initial deployment, each GitHub Actions workflow must have successfully built and pushed its Docker image to Docker Hub. The initial bootstrap uses the commit SHA of a successful build as the image tag rather than relying on the latest tag.

From the central repository:

```bash
export DOCKERHUB_USERNAME=macl0379
export EXPECTED_CONTEXT=k8s-cst8915-cluster

bash scripts/bootstrap.sh
```

The bootstrap script:

1. Identifies successful builds across the six application repositories.
2. Verifies their Docker Hub images.
3. Generates the deployment manifests with the corresponding image tags.
4. Creates the namespace, ConfigMaps and Secrets.
5. Applies the six application manifests.
6. Verifies the rollout of each deployment.

Check the state of the application.

```bash
kubectl get deployments,pods,services -n bestbuy
```

All six application deployments should be ready before proceeding.

For an existing deployment that is already running, the initial bootstrap does not need to be repeated simply to expose the frontends. Apply the updated frontend manifests using the currently deployed image tags, or patch the existing Services as shown below. Keep the source manifests updated as well.

```bash
kubectl patch service store-front -n bestbuy \
  --type merge -p '{"spec":{"type":"LoadBalancer"}}'

kubectl patch service store-admin -n bestbuy \
  --type merge -p '{"spec":{"type":"LoadBalancer"}}'
```

### 7. Accessing the Application

With the storefront and admin page configured as LoadBalancer Services, Azure provisions external IP addresses for both Services.

```bash
kubectl get services -n bestbuy -w
```

Wait for the external IP addresses to be assigned. Press Ctrl+C to stop watching.

| Application | URL |
|---|---|
| Customer storefront | `http://STORE_FRONT_EXTERNAL_IP` |
| Employee and manager dashboard | `http://STORE_ADMIN_EXTERNAL_IP` |

Port forwarding is no longer required to access the two pages through their external IP addresses.

For a controlled demonstration, restrict access to the admin page using `loadBalancerSourceRanges` in the admin Service manifest or another appropriate network access control. A publicly accessible production admin page requires authentication, authorization and HTTPS. The storefront should also use HTTPS in production; browser APIs such as `crypto.randomUUID()` may require a secure context.

### 8. Continuous Integration and Deployment

Once the initial application deployment has been verified, automated deployment can be enabled for each repository.

```bash
for repo in product-service-L8 order-service-L8 \
  makeline-service-L8 analytics-service \
  store-front-L8 store-admin-L8; do

  gh variable set ENABLE_DEPLOYMENT \
    --body true \
    --repo "macl0379/$repo"

done
```

Changes pushed to the `final-project` branch trigger the respective GitHub Actions workflow. The pipeline runs the component's configured tests or checks, builds the Docker image, publishes it to Docker Hub and updates the application deployment in AKS.

The successful execution of both the build and deployment jobs should be verified within each workflow. A successful build with a skipped deployment job is not evidence of a completed automated deployment.

```bash
for repo in product-service-L8 order-service-L8 \
  makeline-service-L8 analytics-service \
  store-front-L8 store-admin-L8; do

  echo "===== $repo ====="
  gh run list --repo "macl0379/$repo" \
    --branch final-project --limit 1

done
```

Verify the images running within AKS.

```bash
kubectl get deployments -n bestbuy \
  -o custom-columns='SERVICE:.metadata.name,IMAGE:.spec.template.spec.containers[*].image'
```

### 9. Application Verification

Retrieve the current external IP addresses from Kubernetes.

```bash
export FRONT_URL="http://$(kubectl get svc store-front \
  -n bestbuy -o jsonpath='{.status.loadBalancer.ingress[0].ip}')"

export ADMIN_URL="http://$(kubectl get svc store-admin \
  -n bestbuy -o jsonpath='{.status.loadBalancer.ingress[0].ip}')"
```

Confirm that neither URL is empty or equal to `http://` before running the following tests. If HTTPS has been configured, use the corresponding HTTPS URLs instead.

Verify the catalogue, categories, orders and analytics endpoints.

```bash
curl -fsS "$FRONT_URL/api/products" | jq length
curl -fsS "$FRONT_URL/api/categories" | jq length
curl -fsS "$ADMIN_URL/api/orders" | jq
curl -fsS "$ADMIN_URL/api/analytics/revenue" | jq
```

The initial catalogue should contain 50 products and 12 categories.

**Order processing and inventory**

1. Open the storefront and place an order.
2. Open the admin page and verify that the order is displayed.
3. Move the order from pending to processing and then fulfilled.
4. Verify that the product quantity is reduced when the order is reserved.
5. Place and cancel another order to verify that the reserved inventory is released.
6. Check the corresponding product and order records within Cosmos DB Data Explorer.
7. Restart product-service and confirm that the stock quantity remains unchanged.

The inventory verification script can also be run from the central repository using the external URLs configured above.

```bash
python3 -u scripts/verify_inventory.py
```

The script creates actual orders and changes inventory, so it should only be run in an isolated demonstration environment.

**Analytics verification**

After fulfilling an order, the line-item events are sent to Event Hubs and processed by Stream Analytics. Completed analytics windows are written to Blob Storage and retrieved by analytics-service for display in the manager dashboard.

Once the analytics windows have completed, use the reconciliation script to compare the managed analytics results with the persisted order records. This script is intended for a matching demonstration dataset with fewer than 200 orders.

```bash
python3 scripts/reconcile.py
```

Verify that the recorded revenue and units sold correspond to the fulfilled orders and exclude any pending or cancelled orders.

---

## Technical Challenges

### Connectivity to Cosmos DB

During the implementation of the makeline-service, requests made through the admin page were returning a 502 error. When attempting to connect to the service directly, I was unable to connect to port 3001. By checking the Docker Compose logs, I was able to determine that the makeline-service had exited after attempting to ping the database.

Initially I was able to make a TCP connection to the Cosmos DB endpoint which indicated that the network connection could be made. This however did not mean that the service was able to authenticate to the database. By modifying the logging to include more details of the error, I was able to identify that the request was being blocked by the database firewall. Further troubleshooting was then required for the Service Bus Listen connection string, which was not being passed to the container under the correct variable name.

### Changes to the Product Schema

When modifying the product-service to include the information needed for an electronics store, changes were made to the names of the fields within the product model. This resulted in some of the values that the order-service was trying to retrieve being undefined and orders were being rejected as unavailable. By comparing the response from the product-service with the values being used in the checkout script, I was able to identify the mismatch between the naming of the fields. The checkout logic was then updated to make use of the current product schema.

### Persistent Inventory

The original product-service held its product information in memory. When implementing the functionality for ordering products, I found that stock was not being reduced as orders were placed. In order to maintain an accurate record of the stock, the product data was moved into Cosmos DB and functionality was added to reserve inventory when the order was received and restore the inventory if it was cancelled.

To ensure that this was working, a test script was created which placed and processed two orders using the same product. The stock initially started at 15, was reduced to 14 when the first order was placed, returned to 15 when the order was cancelled and was reduced to 14 when another order was placed. When that order was fulfilled, the stock remained at 14 rather than being deducted a second time.

### CI/CD and Deployment

During the implementation of the GitHub Actions workflows, issues were encountered with the Docker Hub credentials being passed to the workflow. Although the secrets had been created within the repositories, the names being referenced within the workflow did not always match those that had been configured. The credentials and references were made consistent across the six repositories and successful builds were then recorded.

A separate issue occurred when updating the product-service within AKS. The first attempt to determine the image tag was made from the wrong directory, resulting in an empty SHA in the image reference. After correcting the tag using the commit SHA of the successful workflow, the container was able to pull the image but was still unable to start. Checking the logs in greater detail showed a SCRAM authentication issue with Cosmos DB. The MongoDB driver version was changed to a compatible version and the image was rebuilt, after which the health checks were returning HTTP 200.


## AI Usage & Code Reuse

ChatGPT was used to help modify extend the Algonquin Pet Store Project and create code to help modify the analytics service which was based on the Shop Stream lab from CST8916. It was also used to format this repo, create tests for the different services and help trouble shoot and perform queries. 