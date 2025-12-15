# Multi-stage Dockerfile for designation-service-mongo with local dependencies
# Stage 1: Build commons-data-mongo
FROM maven:3.8.6-openjdk-11-slim AS build-commons-data

WORKDIR /build

# Copy commons-data-mongo project
COPY common-data-mongo/commons-data-mongo /build/commons-data-mongo

# Build and install commons-data-mongo to local Maven repository
WORKDIR /build/commons-data-mongo
RUN mvn clean install -DskipTests

# Stage 2: Build commons-util-mongo
FROM maven:3.8.6-openjdk-11-slim AS build-commons-util

WORKDIR /build

# Copy the built commons-data-mongo artifacts from previous stage
COPY --from=build-commons-data /root/.m2/repository/com/commons/data/mongo /root/.m2/repository/com/commons/data/mongo

# Copy commons-util-mongo project
COPY common-util-mongo/commons-util-mongo /build/commons-util-mongo

# Build and install commons-util-mongo to local Maven repository
WORKDIR /build/commons-util-mongo
RUN mvn clean install -DskipTests

# Stage 3: Build designation-service-mongo
FROM maven:3.8.6-openjdk-11-slim AS build-app

WORKDIR /app

# Copy built artifacts from previous stages
COPY --from=build-commons-data /root/.m2/repository/com/commons/data/mongo /root/.m2/repository/com/commons/data/mongo
COPY --from=build-commons-util /root/.m2/repository/com/commons/util-mongo /root/.m2/repository/com/commons/util-mongo

# Copy pom.xml first for better layer caching
COPY UserManagement/designation-service-mongo/pom.xml .

# Download dependencies
RUN mvn dependency:go-offline -B

# Copy application source code
COPY UserManagement/designation-service-mongo/src ./src

# Build the application
RUN mvn clean package -DskipTests

# Stage 4: Runtime stage with Prometheus JMX exporter
FROM eclipse-temurin:11-jre-alpine

LABEL maintainer="Ritik Singh"

WORKDIR /app

# Install wget and curl for healthcheck
RUN apk add --no-cache wget curl

# Create non-root user for security
RUN addgroup -S appuser && adduser -S appuser -G appuser

# Download Prometheus JMX exporter
RUN wget -q https://repo1.maven.org/maven2/io/prometheus/jmx/jmx_prometheus_javaagent/0.17.2/jmx_prometheus_javaagent-0.17.2.jar

# Create JMX exporter config
RUN printf 'rules:\n- pattern: ".*"' > config.yaml

# Copy the built JAR from build stage
COPY --from=build-app /app/target/designation-service-mongo-0.0.1-SNAPSHOT.jar /app/designation-service-mongo.jar

# Change ownership to non-root user
RUN chown -R appuser:appuser /app

# Switch to non-root user
USER appuser

# Expose application port and JMX exporter port
EXPOSE ${SM_APP_PORT:-6003}
EXPOSE 5000

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=60s --retries=3 \
  CMD curl -f http://localhost:${SM_APP_PORT:-6003}/actuator/health || exit 1

# Run the application with JMX exporter
CMD ["java", "-javaagent:./jmx_prometheus_javaagent-0.17.2.jar=5000:config.yaml", "-jar", "/app/designation-service-mongo.jar"]
