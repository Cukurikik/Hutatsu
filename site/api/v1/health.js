'use strict';
const { handleHealth } = require('../_lib/core.cjs');
module.exports = (req, res) => handleHealth(req, res);
module.exports.config = { maxDuration: 30 };
