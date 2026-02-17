/**
 * Gatling Load Testing Simulation for Rate Limiting
 * 
 * Installation:
 *   Add to pom.xml:
 *   <dependency>
 *     <groupId>io.gatling.highcharts</groupId>
 *     <artifactId>gatling-charts-highcharts</artifactId>
 *     <version>3.9.5</version>
 *     <scope>test</scope>
 *   </dependency>
 *   
 * Run:
 *   mvn gatling:test
 */

import io.gatling.core.Predef._
import io.gatling.http.Predef._
import scala.concurrent.duration._

class RateLimitSimulation extends Simulation {

  val httpProtocol = http
    .baseUrl("http://localhost:8081")
    .acceptHeader("application/json")
    .userAgentHeader("Gatling-RateLimit-Test")

  /**
   * Scenario 1: Concurrent Burst
   * 100 users hit the API simultaneously
   */
  val concurrentBurst = scenario("Concurrent Burst - 100 Users")
    .exec(
      http("GET /api/orders")
        .get("/api/orders")
        .check(status.in(200, 429))
        .check(header("X-RateLimit-Limit").exists)
    )

  /**
   * Scenario 2: Sustained Load
   * Ramp up to 50 users over 10 seconds, sustain for 30 seconds
   */
  val sustainedLoad = scenario("Sustained Load")
    .during(30.seconds) {
      exec(
        http("GET /api/users")
          .get("/api/users")
          .check(status.in(200, 429))
      )
      .pause(1.second)
    }

  /**
   * Scenario 3: Different Clients
   * Test client-based rate limiting
   */
  val multiClientLoad = scenario("Multi-Client Load")
    .exec(session => {
      val clientId = if (scala.util.Random.nextBoolean()) "premium-client" else "basic-client"
      session.set("clientId", clientId)
    })
    .exec(
      http("GET with Client Header")
        .get("/api/hello")
        .header("X-Client-Id", "${clientId}")
        .check(status.in(200, 429))
    )

  setUp(
    // Run concurrent burst with 100 users at once
    concurrentBurst.inject(atOnceUsers(100)),
    
    // Run sustained load with ramp-up
    sustainedLoad.inject(
      rampUsers(50).during(10.seconds)
    ),
    
    // Run multi-client test
    multiClientLoad.inject(
      constantUsersPerSec(20).during(30.seconds)
    )
  ).protocols(httpProtocol)
   .assertions(
     global.responseTime.max.lt(5000),
     global.successfulRequests.percent.gt(0), // Some requests should succeed
     forAll.failedRequests.percent.lt(100)     // Not all should fail
   )
}
