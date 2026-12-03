// Copyright 2026 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     https://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
using System.Threading;
using System.Threading.Tasks;
using Amathus.Common.Weather;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Logging;

namespace Amathus.Web.Controllers
{
    [Produces("application/json")]
    [Route("api/v1/[controller]")]
    [ApiController]
    public class WeatherController : ControllerBase
    {
        private readonly IWeatherService _weatherService;
        private readonly ILogger<WeatherController> _logger;

        public WeatherController(
            IWeatherService weatherService,
            ILogger<WeatherController> logger)
        {
            _weatherService = weatherService;
            _logger = logger;
        }

        [HttpGet]
        public async Task<IActionResult> Get(
            [FromQuery] bool refresh = false,
            CancellationToken cancellationToken = default)
        {
            var snapshot = await _weatherService.GetCyprusWeatherAsync(refresh, cancellationToken);
            if (snapshot == null || snapshot.Cities == null || snapshot.Cities.Count == 0)
            {
                _logger.LogWarning("Cyprus weather snapshot is currently unavailable.");
                return StatusCode(503, new { error = "Weather data is temporarily unavailable." });
            }

            Response.Headers["Cache-Control"] = "public, max-age=300";
            return Ok(snapshot);
        }
    }
}
